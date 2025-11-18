//
//  ContentView.swift
//  NeuroPro
//
//  Main interface with real-time camera and AI processing
//  Mossfire Dusk Design System
//

import SwiftUI
import AVFoundation

struct ContentView: View {
    @EnvironmentObject var metalEngine: MetalEngine
    @EnvironmentObject var appState: AppState

    @StateObject private var cameraManager = CameraManager()
    @StateObject private var neuralProcessor = NeuralProcessor()

    @State private var showPermissionAlert = false
    @State private var selectedFilter: FilterType = .none

    var body: some View {
        ZStack {
            Color.mossfireDark.ignoresSafeArea()

            VStack(spacing: 0) {
                // Camera Preview
                CameraPreviewView(cameraManager: cameraManager)
                    .overlay(
                        DetectionOverlayView(objects: neuralProcessor.detectedObjects)
                    )
                    .overlay(
                        FilterControlsOverlay(
                            selectedFilter: $selectedFilter,
                            cameraManager: cameraManager
                        ),
                        alignment: .topLeading
                    )

                // Control Panel
                ControlPanelView(
                    selectedMode: $appState.selectedMode,
                    isProcessing: $appState.isProcessing,
                    onModeChange: handleModeChange
                )
                .frame(height: 200)
                .background(
                    VisualEffectBlur(blurStyle: .systemUltraThinMaterialDark)
                )

                // Performance Metrics
                if appState.showPerformanceMetrics {
                    PerformanceMetricsView(
                        fps: metalEngine.fps,
                        frameTime: metalEngine.frameTime,
                        gpuUtilization: metalEngine.gpuUtilization,
                        processingTime: neuralProcessor.processingTime
                    )
                    .frame(height: 100)
                    .background(Color.black.opacity(0.8))
                }
            }
        }
        .onAppear {
            setupCamera()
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
            if granted {
                cameraManager.setupCamera()
                cameraManager.onFrameCaptured = { pixelBuffer, texture in
                    neuralProcessor.processFrame(pixelBuffer, mode: appState.selectedMode)

                    // Apply selected filter using Metal
                    if let texture = texture, selectedFilter != .none {
                        applyMetalFilter(to: texture, filter: selectedFilter)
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
    }

    private func applyMetalFilter(to texture: MTLTexture, filter: FilterType) {
        switch filter {
        case .none:
            break
        case .edgeDetection:
            _ = metalEngine.applyEdgeDetection(texture)
        case .preprocess:
            _ = metalEngine.preprocessImage(texture)
        }
    }
}

// MARK: - Camera Preview

struct CameraPreviewView: UIViewRepresentable {
    let cameraManager: CameraManager

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.backgroundColor = .black

        if let previewLayer = cameraManager.previewLayer {
            previewLayer.frame = view.bounds
            view.layer.addSublayer(previewLayer)
        }

        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        if let previewLayer = cameraManager.previewLayer {
            DispatchQueue.main.async {
                previewLayer.frame = uiView.bounds
            }
        }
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
            .offset(x: 0, y: -40)
        }
        .position(x: box.midX, y: box.midY)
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

    private func convertBoundingBox(_ bbox: CGRect, geometry: GeometryProxy) -> CGRect {
        let width = geometry.size.width
        let height = geometry.size.height

        // Vision uses normalized coordinates (0-1) with origin at bottom-left
        let x = bbox.origin.x * width
        let y = (1 - bbox.origin.y - bbox.height) * height
        let w = bbox.width * width
        let h = bbox.height * height

        return CGRect(x: x, y: y, width: w, height: h)
    }
}

// MARK: - Control Panel

struct ControlPanelView: View {
    @Binding var selectedMode: AppState.ProcessingMode
    @Binding var isProcessing: Bool
    let onModeChange: (AppState.ProcessingMode) -> Void

    var body: some View {
        VStack(spacing: 16) {
            Text("AI Processing Mode")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.9))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(AppState.ProcessingMode.allCases) { mode in
                        ModeButton(
                            mode: mode,
                            isSelected: selectedMode == mode
                        ) {
                            selectedMode = mode
                            onModeChange(mode)
                        }
                    }
                }
                .padding(.horizontal)
            }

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
            .padding(.horizontal)
        }
        .padding(.vertical)
    }
}

struct ModeButton: View {
    let mode: AppState.ProcessingMode
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: mode.icon)
                    .font(.system(size: 24))
                    .foregroundColor(isSelected ? .white : .white.opacity(0.6))

                Text(mode.rawValue)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(isSelected ? .white : .white.opacity(0.6))
            }
            .frame(width: 100, height: 80)
            .background(
                RoundedRectangle(cornerRadius: MossfireCornerRadius.md)
                    .fill(isSelected ? Color.mossfirePrimary : Color.mossfireGlass)
            )
            .overlay(
                RoundedRectangle(cornerRadius: MossfireCornerRadius.md)
                    .stroke(isSelected ? Color.mossfireAccent : Color.clear, lineWidth: 2)
            )
            .shadow(color: isSelected ? Color.mossfirePrimary.opacity(0.4) : Color.clear, radius: 12, x: 0, y: 4)
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isSelected)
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

// MARK: - Performance Metrics

struct PerformanceMetricsView: View {
    let fps: Double
    let frameTime: Double
    let gpuUtilization: Float
    let processingTime: Double

    var body: some View {
        HStack(spacing: 20) {
            MetricView(
                title: "FPS",
                value: String(format: "%.1f", fps),
                color: Color.fpsColor(fps)
            )

            MetricView(
                title: "Frame Time",
                value: String(format: "%.1fms", frameTime * 1000),
                color: .mossfireAccent
            )

            MetricView(
                title: "GPU",
                value: String(format: "%.0f%%", gpuUtilization * 100),
                color: Color.gpuColor(gpuUtilization)
            )

            MetricView(
                title: "AI Process",
                value: String(format: "%.1fms", processingTime * 1000),
                color: .mossfireSecondary
            )
        }
        .padding()
        .background(Color.mossfireDark.opacity(0.9))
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
    }
}

// MARK: - Filter Controls

struct FilterControlsOverlay: View {
    @Binding var selectedFilter: FilterType
    let cameraManager: CameraManager

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Metal Filters")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundColor(.white)

            ForEach(FilterType.allCases, id: \.self) { filter in
                Button(action: {
                    selectedFilter = filter
                }) {
                    HStack {
                        Image(systemName: selectedFilter == filter ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(selectedFilter == filter ? .mossfirePrimary : .white.opacity(0.6))

                        Text(filter.displayName)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundColor(.white)
                    }
                }
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.black.opacity(0.7))
        )
        .padding()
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
