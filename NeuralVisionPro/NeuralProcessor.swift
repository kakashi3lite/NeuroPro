//
//  NeuralProcessor.swift
//  NeuralVisionPro
//
//  Metal-accelerated neural network inference engine
//

import AVFoundation
import Foundation
import Metal
import Vision

class NeuralProcessor: ObservableObject {
  private let metalEngine = MetalEngine.shared
  private var visionRequests: [VNRequest] = []

  @Published var detectedObjects: [DetectedObject] = []
  @Published var processingTime: Double = 0.0
  /// Top scene classification (VNClassifyImageRequest) shown in detection mode.
  @Published var sceneDescription: String?
  /// Engine-owned person-segmentation mask for the live silhouette overlay.
  @Published var segmentationMaskTexture: MTLTexture?

  init() {
    setupVisionRequests()
  }

  // MARK: - Vision Setup

  private func setupVisionRequests() {
    // Object detection request
    let objectDetectionRequest = VNRecognizeAnimalsRequest { [weak self] request, error in
      self?.handleObjectDetection(request: request, error: error)
    }
    // Let Vision auto-select the compute device (Neural Engine/GPU);
    // `usesCPUOnly` is deprecated in iOS 17+.
    visionRequests.append(objectDetectionRequest)

    // Scene classification — always yields useful context (1,500 categories)
    // even when no animal is present. No bounding boxes (whole-image labels).
    let classifyRequest = VNClassifyImageRequest { [weak self] request, error in
      guard error == nil,
        let results = request.results as? [VNClassificationObservation]
      else { return }
      let labels = results
        .filter { $0.confidence >= 0.2 }
        .prefix(3)
        .map { "\($0.identifier) \(String(format: "%.0f%%", $0.confidence * 100))" }
      DispatchQueue.main.async {
        self?.sceneDescription = labels.isEmpty ? nil : labels.joined(separator: " · ")
      }
    }
    visionRequests.append(classifyRequest)

    // Additional Vision requests can be added here
  }

  // MARK: - Object Detection

  // Throttle the heavy per-frame AI pass: Vision requests are the dominant
  // cost (10–30 ms each). Running them at ~10 Hz keeps overlays smooth while
  // cutting Neural-Engine/GPU load by ~2/3.
  private var lastProcessTime: CFAbsoluteTime = 0
  private let minProcessInterval: CFTimeInterval = 0.1
  /// Detection constraint: ignore Vision candidates below this confidence.
  private let detectionConfidenceThreshold: Float = 0.5
  /// Detection UX: keep the last confident boxes on screen for up to this long
  /// after the last hit, so the overlay doesn't flicker at the 10 Hz pass rate.
  private let detectionHoldDuration: CFTimeInterval = 0.6
  private var lastDetectionTime: CFAbsoluteTime = 0

  private let neuralQueue = DispatchQueue(label: "com.neuralvision.neural", qos: .userInitiated)

  /// Heavy AI passes are handed to a dedicated queue so the CAPTURE queue never
  /// blocks — Vision `handler.perform` runs synchronously and a single pass can
  /// take 20–50 ms, which at 30–60 fps previously caused dropped frames.
  func processFrame(_ pixelBuffer: CVPixelBuffer, mode: AppState.ProcessingMode) {
    neuralQueue.async { [weak self] in
      self?.processFrameSynchronously(pixelBuffer, mode: mode)
    }
  }

  private func processFrameSynchronously(_ pixelBuffer: CVPixelBuffer, mode: AppState.ProcessingMode) {
    let now = CFAbsoluteTimeGetCurrent()
    guard now - lastProcessTime >= minProcessInterval else { return }
    lastProcessTime = now

    let startTime = CFAbsoluteTimeGetCurrent()

    switch mode {
    case .objectDetection:
      performObjectDetection(pixelBuffer)
    case .styleTransfer:
      break  // Styling runs per-frame in the preview pipeline (GPU), not here.
    case .segmentation:
      performSegmentation(pixelBuffer)
    case .depthEstimation:
      performDepthEstimation(pixelBuffer)
    }

    let endTime = CFAbsoluteTimeGetCurrent()
    DispatchQueue.main.async {
      self.processingTime = endTime - startTime
    }
  }

  private func performObjectDetection(_ pixelBuffer: CVPixelBuffer) {
    let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])

    do {
      try handler.perform(visionRequests)
    } catch {
      print("Failed to perform object detection: \(error)")
    }
  }

  private func handleObjectDetection(request: VNRequest, error: Error?) {
    guard error == nil,
      let results = request.results as? [VNRecognizedObjectObservation]
    else {
      return
    }

    // Detection constraints: only surface detections above the confidence
    // threshold — Vision returns many low-confidence candidates otherwise.
    let objects = results
      .filter { ($0.labels.first?.confidence ?? 0) >= detectionConfidenceThreshold }
      .map { observation -> DetectedObject in
        let bbox = observation.boundingBox
        let label = observation.labels.first?.identifier ?? "Unknown"
        let confidence = observation.labels.first?.confidence ?? 0.0

        return DetectedObject(
          label: label,
          confidence: confidence,
          boundingBox: bbox
        )
      }

    if objects.isEmpty {
      // Hold the last confident detections briefly — between the 10 Hz AI
      // passes Vision sometimes returns nothing, and without this window the
      // overlay flickers off roughly every 0.1 s.
      if CFAbsoluteTimeGetCurrent() - lastDetectionTime >= detectionHoldDuration {
        DispatchQueue.main.async { self.detectedObjects = [] }
      }
      return
    }
    lastDetectionTime = CFAbsoluteTimeGetCurrent()
    DispatchQueue.main.async {
      self.detectedObjects = objects
    }
  }

  // MARK: - Segmentation

  private func performSegmentation(_ pixelBuffer: CVPixelBuffer) {
    let request = VNGeneratePersonSegmentationRequest { [weak self] request, error in
      guard error == nil,
        let results = request.results as? [VNPixelBufferObservation],
        let segmentationMask = results.first
      else { return }

      // Publish an owned copy of the mask for the live silhouette overlay.
      self?.publishSegmentationMask(segmentationMask.pixelBuffer)
    }

    request.qualityLevel = .accurate
    // Vision auto-selects the compute device; `usesCPUOnly` is deprecated in iOS 17+.

    let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])

    do {
      try handler.perform([request])
    } catch {
      print("Segmentation failed: \(error)")
    }
  }

  /// Publishes an engine-owned copy of the segmentation mask for the preview
  /// overlay. Runs on a Vision background queue; Metal objects are thread-safe.
  private func publishSegmentationMask(_ maskBuffer: CVPixelBuffer) {
    guard let texture = createTextureFromPixelBuffer(maskBuffer),
      let owned = metalEngine.copyTexture(texture)
    else { return }
    DispatchQueue.main.async {
      self.segmentationMaskTexture = owned
    }
  }

  // MARK: - Depth Estimation

  /// Depth estimation. NOTE: Vision has NO depth image request on iOS 16
  /// (`VNGenerateDepthImageRequest` does not exist in the Vision framework;
  /// the handoff doc assumed it). Real-time depth requires a dual-camera
  /// device via `AVCaptureDepthDataOutput`. This method performs graceful
  /// capability detection; the full depth pipeline is wired in
  /// `DepthEstimationMode` (Phase 3B).
  private var depthAvailabilityCache: Bool?
  private var depthAnnounced = false

  private func performDepthEstimation(_ pixelBuffer: CVPixelBuffer) {
    // Cache the capability check — DiscoverySession is not cheap per frame.
    if depthAvailabilityCache == nil {
      let discovery = AVCaptureDevice.DiscoverySession(
        deviceTypes: [.builtInDualCamera, .builtInDualWideCamera, .builtInTrueDepthCamera],
        mediaType: .video,
        position: .back
      )
      depthAvailabilityCache = !discovery.devices.isEmpty
    }
    if !depthAnnounced {
      depthAnnounced = true
      print(
        depthAvailabilityCache == true
          ? "📏 Depth estimation: depth-capable camera available"
          : "📏 Depth estimation: no depth-capable camera (requires dual camera)")
    }
  }

  // MARK: - Utilities

  private var textureCache: CVMetalTextureCache?

  private func createTextureFromPixelBuffer(_ pixelBuffer: CVPixelBuffer) -> MTLTexture? {
    let width = CVPixelBufferGetWidth(pixelBuffer)
    let height = CVPixelBufferGetHeight(pixelBuffer)

    guard let device = metalEngine.device else { return nil }

    // Reuse a persistent cache — creating a CVMetalTextureCache per frame is
    // expensive (allocation + driver setup).
    if textureCache == nil {
      var cache: CVMetalTextureCache?
      guard
        CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, device, nil, &cache) == kCVReturnSuccess,
        let cache = cache
      else { return nil }
      textureCache = cache
    }
    guard let textureCache = textureCache else { return nil }

    var texture: CVMetalTexture?
    // Use the buffer's actual pixel format (segmentation masks are
    // single-channel; forcing bgra8Unorm misinterprets them).
    let pixelFormat = CVPixelBufferGetPixelFormatType(pixelBuffer)
    let metalFormat: MTLPixelFormat
    switch pixelFormat {
    case kCVPixelFormatType_OneComponent8:
      metalFormat = .r8Unorm
    case kCVPixelFormatType_OneComponent16Half:
      metalFormat = .r16Float
    case kCVPixelFormatType_OneComponent32Float:
      metalFormat = .r32Float
    default:
      metalFormat = .bgra8Unorm
    }

    guard
      CVMetalTextureCacheCreateTextureFromImage(
        kCFAllocatorDefault,
        textureCache,
        pixelBuffer,
        nil,
        metalFormat,
        width,
        height,
        0,
        &texture
      ) == kCVReturnSuccess
    else {
      return nil
    }

    return CVMetalTextureGetTexture(texture!)
  }
}

// MARK: - Supporting Types

struct DetectedObject: Identifiable {
  let id = UUID()
  let label: String
  let confidence: Float
  let boundingBox: CGRect

  var displayConfidence: String {
    String(format: "%.0f%%", confidence * 100)
  }
}
