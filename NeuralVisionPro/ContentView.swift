//
//  ContentView.swift
//  NeuroPro
//
//  Main interface with real-time camera and AI processing
//  Mossfire Dusk Design System
//

import AVFoundation
import Combine
import Metal
import MetalKit
import QuartzCore
import SwiftUI

struct ContentView: View {
  @EnvironmentObject var metalEngine: MetalEngine
  @EnvironmentObject var appState: AppState

  @StateObject private var cameraManager = CameraManager()
  @StateObject private var neuralProcessor = NeuralProcessor()

  @State private var showPermissionAlert = false
  @State private var selectedFilter: FilterType = .none
  @State private var cameraPermissionGranted = false
  @State private var modeHint: String?
  @AppStorage("performanceMode") private var performanceMode = false
  @Environment(\.scenePhase) private var scenePhase

  var body: some View {
    GeometryReader { proxy in
      let topInset = proxy.safeAreaInsets.top
      let bottomInset = proxy.safeAreaInsets.bottom
      let showSceneChip = appState.selectedMode == .objectDetection

      ZStack {
        // Full-bleed camera feed — every control floats above it as a light
        // glass overlay (native-camera style). No chrome steals feed space.
        Color.mossfireDark

        MetalPreviewView(
          metalEngine: metalEngine,
          cameraManager: cameraManager,
          segmentationMask: appState.selectedMode == .segmentation
            ? neuralProcessor.segmentationMaskTexture
            : nil
        )
          .overlay(DetectionOverlayView(objects: neuralProcessor.detectedObjects))

        // ── Top chrome: compact filter strip + performance toggle ──
        VStack(spacing: MossfireSpacing.xs) {
          HStack(alignment: .center, spacing: MossfireSpacing.sm) {
            FilterChipStrip(selectedFilter: $selectedFilter)
            PerformanceButton(
              isOn: $performanceMode,
              metalFXAvailable: metalEngine.metalFXAvailable
            )
          }

          if showSceneChip {
            SceneLabelChip(description: neuralProcessor.sceneDescription)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, topInset + MossfireSpacing.sm)
        .padding(.horizontal, MossfireSpacing.md)

        // ── Floating status toasts + mode feedback (no layout shift) ──
        VStack(spacing: MossfireSpacing.xs) {
          if cameraManager.thermalState != .nominal {
            ThermalWarningBanner(thermalState: cameraManager.thermalState)
          }
          if cameraManager.systemPressureLevel == .critical
            || cameraManager.systemPressureLevel == .shutdown
          {
            SystemPressureBanner(level: cameraManager.systemPressureLevel)
          }
          if appState.selectedMode == .depthEstimation {
            ModeInfoBanner(
              icon: "cube.transparent",
              message: "Depth mapping ships in the next release — this device supports it (dual camera)."
            )
          }
          if let hint = modeHint {
            ModeHintToast(text: hint)
              .transition(.move(edge: .top).combined(with: .opacity))
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, topInset + (showSceneChip ? 108 : 76))
        .padding(.horizontal, MossfireSpacing.md)

        // ── Performance HUD (developer overlay) ──
        if appState.showPerformanceMetrics {
          PerformanceMetricsView(
            fps: metalEngine.fps,
            frameTime: metalEngine.frameTime,
            gpuUtilization: metalEngine.gpuUtilization,
            processingTime: neuralProcessor.processingTime,
            isProcessing: appState.isProcessing,
            onDismiss: { appState.showPerformanceMetrics = false }
          )
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
          .padding(.bottom, bottomInset + 132)
          .padding(.horizontal, MossfireSpacing.md)
        }

        // ── Bottom chrome: compact mode tab bar ──
        ModeTabBar(
          selectedMode: $appState.selectedMode,
          isProcessing: $appState.isProcessing,
          onModeChange: handleModeChange
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, bottomInset + MossfireSpacing.xs)
      }
      .ignoresSafeArea()
    }
    .animation(.easeInOut(duration: 0.25), value: cameraManager.thermalState)
    .task(id: modeHint) {
      guard modeHint != nil else { return }
      try? await Task.sleep(nanoseconds: 1_600_000_000)
      withAnimation(.easeOut(duration: 0.3)) { modeHint = nil }
    }
    .onAppear {
      setupCamera()
      UIApplication.shared.isIdleTimerDisabled = true  // camera app: keep screen on
      #if DEBUG
        applyDebugLaunchArguments()
      #endif
    }
    .onChange(of: scenePhase) { phase in
      switch phase {
      case .active:
        UIApplication.shared.isIdleTimerDisabled = true
        appState.isProcessing = true
        if cameraPermissionGranted {
          cameraManager.startSession()
        }
      case .background, .inactive:
        // Pause the camera & allow the screen to sleep when not in use.
        UIApplication.shared.isIdleTimerDisabled = false
        appState.isProcessing = false
        cameraManager.stopSession()
      @unknown default:
        break
      }
    }
    .alert("Camera Permission Required", isPresented: $showPermissionAlert) {
      Button("Settings") {
        if let url = URL(string: UIApplication.openSettingsURLString) {
          UIApplication.shared.open(url)
        }
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("Please grant camera access to use NeuroPro")
    }
  }

  private func setupCamera() {
    CameraManager.checkPermissions { granted in
      cameraPermissionGranted = granted
      if granted {
        cameraManager.setupCamera()
        appState.isProcessing = true
        cameraManager.onFrameCaptured = { pixelBuffer, texture in
          neuralProcessor.processFrame(pixelBuffer, mode: appState.selectedMode)

          // Render the freshest frame straight to the CAMetalLayer — no
          // main-thread hop or runloop scheduling → minimal display latency.
          if let texture = texture,
            let display = displayedTexture(from: texture) {
            cameraManager.previewRenderer?.render(display)
          }
        }
        cameraManager.startSession()
      } else {
        showPermissionAlert = true
      }
    }
  }

  private func handleModeChange(_ mode: AppState.ProcessingMode) {
    print("🔄 Switching to mode: \(mode.rawValue)")
    appState.selectedMode = mode
    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
      modeHint = mode.hint
    }
  }

  #if DEBUG
  /// On-device test hook: launch with `-debugMode <name>` and/or
  /// `-debugFilter <name>` (e.g. `-debugMode Segmentation`) to drive the UI to
  /// a known state so every feature can be verified live. Compiled out of
  /// Release builds.
  private func applyDebugLaunchArguments() {
    let args = ProcessInfo.processInfo.arguments

    func value(for flag: String) -> String? {
      guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
      return args[i + 1]
    }

    if let raw = value(for: "-debugMode"),
      let mode = AppState.ProcessingMode.allCases.first(where: {
        $0.rawValue.lowercased() == raw.lowercased() || "\($0)".lowercased() == raw.lowercased()
      }) {
      handleModeChange(mode)
    }

    if let raw = value(for: "-debugFilter"),
      let filter = FilterType.allCases.first(where: {
        $0.rawValue.lowercased() == raw.lowercased() || "\($0)".lowercased() == raw.lowercased()
      }) {
      selectedFilter = filter
    }

    // Force the metrics HUD on/off (persisted) for demo framing.
    if let raw = value(for: "-debugMetrics"), raw.lowercased() == "off" {
      appState.showPerformanceMetrics = false
    } else if let raw = value(for: "-debugMetrics"), raw.lowercased() == "on" {
      appState.showPerformanceMetrics = true
    }
  }
  #endif

  private func displayedTexture(from texture: MTLTexture) -> MTLTexture? {
    // 1. Apply the selected filter.
    var result: MTLTexture?
    switch selectedFilter {
    case .none:
      // Owned copy — the raw camera texture wraps a recycled CVPixelBuffer
      // that is only valid inside the capture callback.
      result = metalEngine.copyTexture(texture)
    case .edgeDetection:
      result = metalEngine.applyFilter(.edgeDetection, to: texture, performanceMode: performanceMode)
    case .preprocess:
      result = metalEngine.applyFilter(.preprocess, to: texture, performanceMode: performanceMode)
    }

    // 2. Apply the mode's live visual effect (Style Transfer styles the feed).
    if let result = result, appState.selectedMode == .styleTransfer {
      return metalEngine.applyStyleTransfer(result)
    }
    return result
  }
}

// MARK: - Scene Label Chip

struct SceneLabelChip: View {
  let description: String?

  var body: some View {
    if let description = description, !description.isEmpty {
      Text(description)
        .font(MossfireTypography.captionFont)
        .fontWeight(.semibold)
        .foregroundColor(.white)
        .lineLimit(1)
        .padding(.horizontal, MossfireSpacing.md)
        .padding(.vertical, MossfireSpacing.xs)
        .background(
          Capsule().fill(Color.mossfireDark.opacity(0.7))
        )
        .padding(.top, MossfireSpacing.md)
        .shadow(color: .black.opacity(0.35), radius: 8, x: 0, y: 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Scene: \(description)")
    }
  }
}

// MARK: - Mode Hint Toast

/// Transient confirmation shown after switching AI modes. Auto-dismisses via
/// the `.task(id: modeHint)` on the root view.
struct ModeHintToast: View {
  let text: String

  var body: some View {
    HStack(spacing: 6) {
      Image(systemName: "sparkles")
        .font(.system(size: 12, weight: .semibold))
        .foregroundColor(.mossfireAccent)
      Text(text)
        .font(.system(size: 13, weight: .semibold, design: .rounded))
        .foregroundColor(.white)
    }
    .padding(.horizontal, MossfireSpacing.md)
    .padding(.vertical, MossfireSpacing.xs)
    .background(Capsule().fill(Color.mossfireDark.opacity(0.85)))
    .overlay(Capsule().stroke(Color.mossfirePrimary.opacity(0.5), lineWidth: 1))
    .shadow(color: .black.opacity(0.3), radius: 10, x: 0, y: 3)
    .accessibilityElement(children: .combine)
    .accessibilityLabel(text)
  }
}

// MARK: - Mode Info Banner

struct ModeInfoBanner: View {
  let icon: String
  let message: String

  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: icon)
        .font(.system(size: 14, weight: .semibold))
      Text(message)
        .font(MossfireTypography.captionFont)
        .fontWeight(.semibold)
    }
    .foregroundColor(.white)
    .padding(.horizontal, MossfireSpacing.md)
    .padding(.vertical, MossfireSpacing.sm)
    .background(Capsule().fill(Color.mossfireInfo.opacity(0.92)))
    .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))
    .shadow(color: .black.opacity(0.3), radius: 10, x: 0, y: 3)
    .accessibilityElement(children: .combine)
  }
}

// MARK: - Performance Toggle

/// Circular performance-mode toggle. When enabled it fills with the brand
/// color and glows — this doubles as the MetalFX indicator, so no separate
/// badge is needed.
struct PerformanceButton: View {
  @Binding var isOn: Bool
  let metalFXAvailable: Bool

  var body: some View {
    Button {
      withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
        isOn.toggle()
      }
    } label: {
      Image(systemName: isOn ? "speedometer.fill" : "speedometer")
        .font(.system(size: 20, weight: .semibold))
        .foregroundColor(isOn ? .white : .white.opacity(0.85))
        .frame(width: 44, height: 44)
        .background(
          Circle().fill(isOn ? Color.mossfirePrimary : Color.mossfireDark.opacity(0.6))
        )
        .overlay(
          Circle().stroke(Color.white.opacity(isOn ? 0 : 0.08), lineWidth: 1)
        )
        .shadow(
          color: isOn ? Color.mossfirePrimary.opacity(0.5) : .clear,
          radius: 8, x: 0, y: 2
        )
    }
    .accessibilityLabel("Performance Mode")
    .accessibilityValue(isOn ? "On" : "Off")
    .accessibilityHint(
      metalFXAvailable
        ? "Renders at half resolution and upscales with MetalFX"
        : "Renders at reduced resolution to improve frame rate"
    )
  }
}

// MARK: - System Pressure Banner

struct SystemPressureBanner: View {
  let level: AVCaptureDevice.SystemPressureState.Level

  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: "exclamationmark.triangle.fill")
        .font(.system(size: 14, weight: .semibold))
      Text(message)
        .font(MossfireTypography.captionFont)
        .fontWeight(.semibold)
    }
    .foregroundColor(.white)
    .padding(.horizontal, MossfireSpacing.md)
    .padding(.vertical, MossfireSpacing.sm)
    .background(Capsule().fill(Color.mossfireError.opacity(0.92)))
    .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))
    .shadow(color: .black.opacity(0.3), radius: 10, x: 0, y: 3)
    .accessibilityElement(children: .combine)
  }

  private var message: String {
    if level == .critical {
      return "Camera under heavy pressure — reducing frame rate"
    } else if level == .shutdown {
      return "Camera near shutdown — capture may interrupt"
    } else {
      return "Camera system pressure elevated"
    }
  }
}

// MARK: - Thermal Warning Banner

struct ThermalWarningBanner: View {
  let thermalState: ProcessInfo.ThermalState

  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: "thermometer.medium")
        .font(.system(size: 14, weight: .semibold))
      Text(message)
        .font(MossfireTypography.captionFont)
        .fontWeight(.semibold)
    }
    .foregroundColor(.white)
    .padding(.horizontal, MossfireSpacing.md)
    .padding(.vertical, MossfireSpacing.sm)
    .background(Capsule().fill(Color.mossfireWarning.opacity(0.92)))
    .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))
    .shadow(color: .black.opacity(0.3), radius: 10, x: 0, y: 3)
    .accessibilityElement(children: .combine)
  }

  private var message: String {
    switch thermalState {
    case .serious:
      return "Device warming up — reducing frame rate to 30 FPS"
    case .critical:
      return "Device very hot — reducing frame rate to 15 FPS"
    default:
      return "Thermal management active"
    }
  }
}

// MARK: - Metal Preview (low-latency camera feed)

/// Preview backed by a CAMetalLayer. Frames are rendered DIRECTLY from the
/// capture queue into the layer — no main-thread hop or runloop scheduling —
/// which minimizes the perceived live-feed delay in real-world use.
struct MetalPreviewView: UIViewRepresentable {
  let metalEngine: MetalEngine
  let cameraManager: CameraManager
  let segmentationMask: MTLTexture?

  func makeCoordinator() -> Coordinator {
    Coordinator(metalEngine: metalEngine, cameraManager: cameraManager)
  }

  func makeUIView(context: Context) -> PreviewMetalView {
    let view = PreviewMetalView(frame: .zero)
    view.backgroundColor = .black
    context.coordinator.attach(to: view)
    return view
  }

  func updateUIView(_ uiView: PreviewMetalView, context: Context) {
    context.coordinator.setSegmentationMask(segmentationMask)
  }

  final class Coordinator {
    let metalEngine: MetalEngine
    let cameraManager: CameraManager
    private var renderer: PreviewRenderer?

    init(metalEngine: MetalEngine, cameraManager: CameraManager) {
      self.metalEngine = metalEngine
      self.cameraManager = cameraManager
    }

    func attach(to view: PreviewMetalView) {
      let renderer = PreviewRenderer(metalEngine: metalEngine)
      renderer.attach(layer: view.metalLayer)
      self.renderer = renderer
      cameraManager.previewRenderer = renderer
    }

    func setSegmentationMask(_ mask: MTLTexture?) {
      renderer?.setOverlay(mask)
    }
  }
}

/// UIView whose layer is a CAMetalLayer (the lowest-latency drawable path).
final class PreviewMetalView: UIView {
  override class var layerClass: AnyClass { CAMetalLayer.self }

  var metalLayer: CAMetalLayer {
    layer as! CAMetalLayer
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    let scale = window?.screen.scale ?? UIScreen.main.scale
    metalLayer.pixelFormat = .bgra8Unorm
    metalLayer.framebufferOnly = true
    metalLayer.contentsScale = scale
    metalLayer.drawableSize = CGSize(width: bounds.width * scale, height: bounds.height * scale)
  }
}

/// Renders the latest frame to the CAMetalLayer from the capture queue.
final class PreviewRenderer {
  let metalEngine: MetalEngine
  private weak var layer: CAMetalLayer?
  private var overlayTexture: MTLTexture?
  private let overlayColor = simd_float4(0.91, 0.49, 0.24, 1.0)
  private var overlayOpacity: Float = 0.0

  init(metalEngine: MetalEngine) {
    self.metalEngine = metalEngine
  }

  func attach(layer: CAMetalLayer) {
    self.layer = layer
  }

  func setOverlay(_ mask: MTLTexture?) {
    overlayTexture = mask
    overlayOpacity = mask != nil ? 0.65 : 0.0
  }

  /// Call from the capture queue (serialized). CAMetalLayer drawable acquisition
  /// and presentation are safe from a background thread in this pattern.
  func render(_ texture: MTLTexture) {
    guard let layer = layer,
      let drawable = layer.nextDrawable(),
      let commandQueue = metalEngine.commandQueue,
      let commandBuffer = commandQueue.makeCommandBuffer()
    else { return }

    metalEngine.render(
      texture,
      overlay: overlayTexture,
      overlayColor: overlayColor,
      overlayOpacity: overlayOpacity,
      into: drawable,
      commandBuffer: commandBuffer
    )
    commandBuffer.present(drawable)
    commandBuffer.commit()
  }
}

// MARK: - Detection Overlay

struct DetectionOverlayView: View {
  let objects: [DetectedObject]

  var body: some View {
    GeometryReader { geometry in
      ForEach(objects) { object in
        DetectionBoxView(object: object, geometry: geometry)
      }
    }
  }
}

struct DetectionBoxView: View {
  let object: DetectedObject
  let geometry: GeometryProxy

  var body: some View {
    let box = convertBoundingBox(object.boundingBox, geometry: geometry)
    let boxColor = confidenceColor(object.confidence)
    // Near the top of the screen the label flips BELOW the box so it never
    // clips into the Dynamic Island / status-bar area.
    let labelBelow = box.midY < 88

    ZStack(alignment: .topLeading) {
      Rectangle()
        .stroke(boxColor, lineWidth: 3)
        .frame(width: box.width, height: box.height)
        .shadow(color: boxColor.opacity(0.5), radius: 8, x: 0, y: 0)

      VStack(alignment: .leading, spacing: 2) {
        Text(object.label)
          .font(.system(size: 14, weight: .bold, design: .rounded))
          .foregroundColor(.white)

        Text(object.displayConfidence)
          .font(.system(size: 12, weight: .semibold, design: .monospaced))
          .foregroundColor(boxColor)
      }
      .padding(8)
      .background(Color.mossfireDark.opacity(0.85))
      .cornerRadius(MossfireCornerRadius.sm)
      .overlay(
        RoundedRectangle(cornerRadius: MossfireCornerRadius.sm)
          .stroke(boxColor.opacity(0.5), lineWidth: 1)
      )
      .offset(x: 0, y: labelBelow ? box.height + 8 : -40)
    }
    .position(x: box.midX, y: box.midY)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(object.label) detected with \(object.displayConfidence) confidence")
  }

  private func confidenceColor(_ confidence: Float) -> Color {
    if confidence >= 0.8 {
      return .mossfireSuccess
    } else if confidence >= 0.6 {
      return .mossfireAccent
    } else {
      return .mossfireWarning
    }
  }

  /// Maps a Vision normalized bounding box (origin bottom-left) into the view's
  /// coordinates, accounting for the preview's aspect-FILL crop so the box lines
  /// up exactly with what's visible on screen.
  private func convertBoundingBox(_ bbox: CGRect, geometry: GeometryProxy) -> CGRect {
    let viewW = geometry.size.width
    let viewH = geometry.size.height
    guard viewW > 0, viewH > 0 else { return .zero }

    // Camera frame aspect after 90° rotation (1080p → portrait 9:16).
    let frameAspect: CGFloat = 9.0 / 16.0
    let viewAspect = viewW / viewH

    // Aspect-fill: the frame covers the view; compute the visible fraction and
    // the centered offset (in frame-normalized coordinates).
    let fractionX: CGFloat
    let fractionY: CGFloat
    if frameAspect > viewAspect {
      fractionX = viewAspect / frameAspect  // crop horizontal
      fractionY = 1.0
    } else {
      fractionX = 1.0
      fractionY = frameAspect / viewAspect  // crop vertical
    }
    let offsetX = (1.0 - fractionX) / 2.0
    let offsetY = (1.0 - fractionY) / 2.0

    // Vision box is normalized with origin at bottom-left; clamp to the
    // visible region so boxes are never drawn over cropped-away areas.
    let x0 = max(bbox.origin.x, offsetX)
    let x1 = min(bbox.origin.x + bbox.width, offsetX + fractionX)
    let y0 = max(bbox.origin.y, offsetY)
    let y1 = min(bbox.origin.y + bbox.height, offsetY + fractionY)
    guard x1 > x0, y1 > y0 else { return .zero }  // fully cropped out

    let x = (x0 - offsetX) / fractionX * viewW
    let w = (x1 - x0) / fractionX * viewW
    let bottom = (y0 - offsetY) / fractionY * viewH
    let top = (y1 - offsetY) / fractionY * viewH
    let y = viewH - top
    let h = top - bottom

    return CGRect(x: x, y: y, width: w, height: h)
  }
}

// MARK: - Mode Tab Bar

/// Compact bottom tab bar for the four AI modes. One row, no header, no
/// decorative status filler — the active mode is unmistakable and the feed
/// keeps ~100pt more screen than the old control panel.
struct ModeTabBar: View {
  @Binding var selectedMode: AppState.ProcessingMode
  @Binding var isProcessing: Bool
  let onModeChange: (AppState.ProcessingMode) -> Void

  var body: some View {
    HStack(spacing: MossfireSpacing.xs) {
      ForEach(AppState.ProcessingMode.allCases) { mode in
        ModeTabItem(
          mode: mode,
          isSelected: selectedMode == mode,
          isProcessing: isProcessing && selectedMode == mode
        ) {
          selectedMode = mode
          onModeChange(mode)
        }
      }
    }
    .padding(.horizontal, MossfireSpacing.md)
    .padding(.vertical, MossfireSpacing.sm)
    .background(
      VisualEffectBlur(blurStyle: .systemUltraThinMaterialDark)
        .clipShape(RoundedRectangle(cornerRadius: MossfireCornerRadius.xl))
    )
    .overlay(
      RoundedRectangle(cornerRadius: MossfireCornerRadius.xl)
        .stroke(Color.white.opacity(0.08), lineWidth: 1)
    )
    .shadow(color: .black.opacity(0.25), radius: 16, x: 0, y: 6)
  }
}

struct ModeTabItem: View {
  let mode: AppState.ProcessingMode
  let isSelected: Bool
  let isProcessing: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      VStack(spacing: 6) {
        ZStack(alignment: .bottomTrailing) {
          Image(systemName: mode.icon)
            .font(.system(size: 22, weight: .medium))
            .foregroundColor(isSelected ? .white : .white.opacity(0.65))

          if isProcessing {
            Circle()
              .fill(Color.mossfireSuccess)
              .frame(width: 8, height: 8)
          }
        }

        Text(mode.rawValue)
          .font(.system(size: 10, weight: .semibold, design: .rounded))
          .lineLimit(1)
          .minimumScaleFactor(0.75)
          .foregroundColor(isSelected ? .white : .white.opacity(0.65))
      }
      .frame(maxWidth: .infinity)
      .frame(height: 64)
      .background(
        RoundedRectangle(cornerRadius: MossfireCornerRadius.lg)
          .fill(isSelected ? Color.mossfirePrimary.opacity(0.9) : Color.clear)
      )
      .overlay(
        RoundedRectangle(cornerRadius: MossfireCornerRadius.lg)
          .stroke(isSelected ? Color.mossfireAccent.opacity(0.6) : Color.clear, lineWidth: 1.5)
      )
    }
    .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isSelected)
    .accessibilityLabel(mode.rawValue)
    .accessibilityHint("Double tap to switch to \(mode.rawValue) mode")
    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
  }
}

struct StatusIndicator: View {
  let title: String
  let status: String
  let color: Color

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title)
        .font(.system(size: 10, weight: .medium, design: .rounded))
        .foregroundColor(.white.opacity(0.6))

      HStack(spacing: 4) {
        Circle()
          .fill(color)
          .frame(width: 8, height: 8)

        Text(status)
          .font(.system(size: 12, weight: .semibold, design: .monospaced))
          .foregroundColor(.white)
      }
    }
  }
}

// MARK: - Performance Metrics (developer HUD)

/// Floating HUD — floats above the feed (bottom), never steals layout space.
/// Includes a dismiss control so consumer-facing shots can hide it.
struct PerformanceMetricsView: View {
  let fps: Double
  let frameTime: Double
  let gpuUtilization: Float
  let processingTime: Double
  let isProcessing: Bool
  let onDismiss: () -> Void

  var body: some View {
    VStack(spacing: MossfireSpacing.sm) {
      HStack {
        Text("Performance")
          .font(.system(size: 10, weight: .bold, design: .rounded))
          .foregroundColor(.white.opacity(0.5))
          .textCase(.uppercase)
        Spacer()
        Button(action: onDismiss) {
          Image(systemName: "xmark.circle.fill")
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(.white.opacity(0.6))
        }
        .accessibilityLabel("Hide performance metrics")
      }

      HStack(spacing: 16) {
        MetricView(
          title: "FPS",
          value: String(format: "%.1f", fps),
          color: Color.fpsColor(fps)
        )

        MetricView(
          title: "Frame",
          value: String(format: "%.1fms", frameTime * 1000),
          color: .mossfireAccent
        )

        MetricView(
          title: "GPU",
          value: String(format: "%.0f%%", gpuUtilization * 100),
          color: Color.gpuColor(gpuUtilization)
        )

        MetricView(
          title: "AI",
          value: String(format: "%.1fms", processingTime * 1000),
          color: .mossfireSecondary
        )
      }

      Divider().overlay(Color.white.opacity(0.12))

      HStack(spacing: 20) {
        StatusIndicator(
          title: "Neural Engine",
          status: isProcessing ? "Active" : "Idle",
          color: isProcessing ? .mossfireSuccess : .gray
        )

        StatusIndicator(
          title: "Metal GPU",
          status: "Optimized",
          color: .mossfirePrimary
        )

        StatusIndicator(
          title: "Privacy",
          status: "On-Device",
          color: .mossfireSecondary
        )
      }
    }
    .padding(.horizontal, MossfireSpacing.md)
    .padding(.vertical, MossfireSpacing.sm)
    .background(Color.mossfireDark.opacity(0.88))
    .clipShape(RoundedRectangle(cornerRadius: MossfireCornerRadius.lg))
    .overlay(
      RoundedRectangle(cornerRadius: MossfireCornerRadius.lg)
        .stroke(Color.white.opacity(0.08), lineWidth: 1)
    )
    .shadow(color: .black.opacity(0.3), radius: 12, x: 0, y: 4)
  }
}

struct MetricView: View {
  let title: String
  let value: String
  let color: Color

  var body: some View {
    VStack(spacing: 4) {
      Text(value)
        .font(.system(size: 18, weight: .bold, design: .monospaced))
        .foregroundColor(color)

      Text(title)
        .font(.system(size: 10, weight: .medium, design: .rounded))
        .foregroundColor(.white.opacity(0.7))
    }
    .frame(maxWidth: .infinity)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(title): \(value)")
    .accessibilityHint("Current \(title) reading")
  }
}

// MARK: - Filter Strip

/// Compact scrollable filter-chip strip — one row, no header, minimal feed
/// occlusion. Sits at the top-leading edge, clear of the Dynamic Island, so
/// the live feed stays the hero of the screen.
struct FilterChipStrip: View {
  @Binding var selectedFilter: FilterType

  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: MossfireSpacing.xs) {
        ForEach(FilterType.allCases, id: \.self) { filter in
          FilterChip(filter: filter, isSelected: selectedFilter == filter) {
            selectedFilter = filter
          }
        }
      }
      .padding(.horizontal, 6)
    }
    .frame(height: 48)
    .background(Capsule().fill(Color.mossfireDark.opacity(0.6)))
    .overlay(Capsule().stroke(Color.white.opacity(0.08), lineWidth: 1))
    .clipShape(Capsule())
  }
}

/// A single selectable filter chip (44pt minimum tap target).
struct FilterChip: View {
  let filter: FilterType
  let isSelected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
          .font(.system(size: 11, weight: .semibold))
        Text(filter.displayName)
          .font(.system(size: 12, weight: .semibold, design: .rounded))
      }
      .foregroundColor(isSelected ? .white : .white.opacity(0.8))
      .padding(.horizontal, MossfireSpacing.md)
      .frame(minHeight: 44)
      .background(
        Capsule().fill(isSelected ? Color.mossfirePrimary : Color.mossfireGlass)
      )
      .overlay(
        Capsule().stroke(isSelected ? Color.mossfireAccent : Color.clear, lineWidth: 1)
      )
    }
    .accessibilityLabel(filter.displayName)
    .accessibilityHint(isSelected ? "Active filter" : "Double tap to apply")
  }
}

// MARK: - Visual Effect Blur

struct VisualEffectBlur: UIViewRepresentable {
  var blurStyle: UIBlurEffect.Style

  func makeUIView(context: Context) -> UIVisualEffectView {
    return UIVisualEffectView(effect: UIBlurEffect(style: blurStyle))
  }

  func updateUIView(_ uiView: UIVisualEffectView, context: Context) {
    uiView.effect = UIBlurEffect(style: blurStyle)
  }
}

// MARK: - Supporting Types

enum FilterType: String, CaseIterable {
  case none = "None"
  case edgeDetection = "Edge Detection"
  case preprocess = "Preprocess"

  var displayName: String { rawValue }
}
