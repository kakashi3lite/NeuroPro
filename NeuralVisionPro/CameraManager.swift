//
//  CameraManager.swift
//  NeuralVisionPro
//
//  High-performance camera capture with Metal integration
//

import Foundation
import AVFoundation
import CoreVideo
import Metal
import Combine

class CameraManager: NSObject, ObservableObject {
    @Published var isRunning = false
    @Published var thermalState: ProcessInfo.ThermalState = .nominal
    @Published var systemPressureLevel: AVCaptureDevice.SystemPressureState.Level = .nominal

    private let captureSession = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.neuralvision.camera", qos: .userInteractive)

    private var videoOutput: AVCaptureVideoDataOutput?
    private var textureCache: CVMetalTextureCache?
    private var activeCameraDevice: AVCaptureDevice?

    private let metalEngine = MetalEngine.shared
    private let thermalObserver = ThermalObserver()
    private var cancellables = Set<AnyCancellable>()
    private var pressureObservation: NSKeyValueObservation?

    var onFrameCaptured: ((CVPixelBuffer, MTLTexture?) -> Void)?
    /// Set by MetalPreviewView; renders each frame at capture rate (low latency).
    var previewRenderer: PreviewRenderer?

    override init() {
        super.init()
        observeThermalState()
    }

    deinit {
        pressureObservation?.invalidate()
    }

    // MARK: - Setup

    /// Creates the Metal texture cache lazily. Requires `MetalEngine.device`,
    /// which only exists after `MetalEngine.initialize()`. Previously this ran
    /// in `init()` before the engine was initialized, so the cache was never
    /// created and every frame silently skipped Metal texture creation.
    private func ensureTextureCache() -> Bool {
        guard let device = metalEngine.device else {
            print("⚠️ MetalEngine not initialized yet; deferring texture cache")
            return false
        }
        if textureCache != nil { return true }

        var cache: CVMetalTextureCache?
        guard CVMetalTextureCacheCreate(
            kCFAllocatorDefault,
            nil,
            device,
            nil,
            &cache
        ) == kCVReturnSuccess, let cache = cache else {
            print("❌ Failed to create Metal texture cache")
            return false
        }
        textureCache = cache
        return true
    }

    // MARK: - Thermal Management

    private func observeThermalState() {
        thermalObserver.$recommendedFPS
            .dropFirst()
            .receive(on: sessionQueue)
            .sink { [weak self] fps in
                self?.applyFrameRate(fps)
            }
            .store(in: &cancellables)

        thermalObserver.$thermalState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                self?.thermalState = state
            }
            .store(in: &cancellables)
    }

    /// Maps camera system pressure to a safe frame rate and combines it with the
    /// thermal recommendation (most conservative wins).
    private func handleSystemPressure(_ state: AVCaptureDevice.SystemPressureState) {
        // `Level` is a typed-enum struct (not a Swift enum), so use equality checks.
        let pressureFPS: Int
        if state.level == .nominal || state.level == .fair {
            pressureFPS = 60
        } else if state.level == .serious {
            pressureFPS = 30
        } else if state.level == .critical {
            pressureFPS = 15
        } else if state.level == .shutdown {
            pressureFPS = 15
        } else {
            pressureFPS = 60
        }

        let effectiveFPS = min(pressureFPS, thermalObserver.recommendedFPS)

        sessionQueue.async { [weak self] in
            self?.applyFrameRate(effectiveFPS)
        }

        DispatchQueue.main.async {
            self.systemPressureLevel = state.level
        }

        if state.level == .critical || state.level == .shutdown {
            print("⚠️ Camera system pressure \(state.level) — throttled to \(effectiveFPS) FPS")
        }
    }

    /// Applies a target frame rate to the active camera device (thermal/pressure
    /// throttling). The target is CLAMPED to the device's supported ranges —
    /// `setActiveVideoMinFrameDuration:` raises an uncaught ObjC exception for
    /// unsupported durations, which Swift cannot catch. (This was the device
    /// crash: 60 FPS requested on a format capped at 30 FPS.)
    /// Runs on `sessionQueue`, which is also where the device is configured.
    private func applyFrameRate(_ fps: Int) {
        guard let device = activeCameraDevice,
              let clamped = clampedFrameRate(Double(max(fps, 1)), on: device) else { return }
        let timescale = Int32(clamped.rounded())
        let duration = CMTime(value: 1, timescale: timescale)

        do {
            try device.lockForConfiguration()
            device.activeVideoMinFrameDuration = duration
            device.activeVideoMaxFrameDuration = duration
            device.unlockForConfiguration()
            print("🎛️ Camera frame rate → \(Int(clamped)) FPS")
        } catch {
            print("❌ Failed to adjust camera frame rate: \(error)")
        }
    }

    /// Clamps a target frame rate to the frame-rate ranges the active format
    /// supports. Returns nil when the format exposes no ranges.
    private func clampedFrameRate(_ targetFPS: Double, on device: AVCaptureDevice) -> Double? {
        let ranges = device.activeFormat.videoSupportedFrameRateRanges
        guard !ranges.isEmpty else { return nil }

        // Prefer a range that directly contains the target.
        if ranges.contains(where: {
            targetFPS >= Double($0.minFrameRate) && targetFPS <= Double($0.maxFrameRate)
        }) {
            return targetFPS
        }
        // Otherwise clamp to the widest range's bounds.
        guard let widest = ranges.max(by: { $0.maxFrameRate < $1.maxFrameRate }) else { return nil }
        return min(max(targetFPS, Double(widest.minFrameRate)), Double(widest.maxFrameRate))
    }

    func setupCamera() {
        sessionQueue.async { [weak self] in
            self?.configureCaptureSession()
        }
    }

    private func configureCaptureSession() {
        captureSession.beginConfiguration()

        // Set session preset for high quality
        if captureSession.canSetSessionPreset(.hd1920x1080) {
            captureSession.sessionPreset = .hd1920x1080
        } else if captureSession.canSetSessionPreset(.hd1280x720) {
            captureSession.sessionPreset = .hd1280x720
        }

        // Add camera input
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: camera),
              captureSession.canAddInput(input) else {
            print("❌ Failed to add camera input")
            captureSession.commitConfiguration()
            return
        }

        captureSession.addInput(input)
        activeCameraDevice = camera

        // Monitor camera system pressure — Apple's recommended signal for
        // capture frame-rate throttling (KVO on systemPressureState, iOS 11.1+).
        pressureObservation = camera.observe(\.systemPressureState, options: [.initial, .new]) {
            [weak self] device, _ in
            self?.handleSystemPressure(device.systemPressureState)
        }

        // Pick a 60fps-capable format BEFORE tuning settings — the session
        // preset alone selects 1080p30, which silently clamps our 60fps target
        // down to 30.
        selectBestFormat(for: camera)

        // Configure camera for best performance
        configureCameraSettings(camera)

        // Add video output
        let output = AVCaptureVideoDataOutput()
        output.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: sessionQueue)

        guard captureSession.canAddOutput(output) else {
            print("❌ Failed to add video output")
            captureSession.commitConfiguration()
            return
        }

        captureSession.addOutput(output)
        videoOutput = output

        // Configure video connection
        if let connection = output.connection(with: .video) {
            if connection.isVideoStabilizationSupported {
                connection.preferredVideoStabilizationMode = .auto
            }
            if #available(iOS 17.0, *) {
                // Portrait = 90° rotation (modern API; legacy API deprecated in iOS 17)
                if connection.isVideoRotationAngleSupported(90) {
                    connection.videoRotationAngle = 90
                }
            } else if connection.isVideoOrientationSupported {
                connection.videoOrientation = .portrait
            }
        }

        captureSession.commitConfiguration()

        print("✅ Camera configured successfully")
    }

    private func configureCameraSettings(_ device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()

            // Enable auto focus
            if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }

            // Enable auto exposure
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }

            // Enable auto white balance
            if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                device.whiteBalanceMode = .continuousAutoWhiteBalance
            }

            // Target 60 FPS, clamped to what the active format actually supports.
            // (Setting an unsupported duration raises an uncaught ObjC exception.)
            if let clamped = clampedFrameRate(60, on: device) {
                let timescale = Int32(clamped.rounded())
                device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: timescale)
                device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: timescale)
            }

            device.unlockForConfiguration()
        } catch {
            print("❌ Failed to configure camera settings: \(error)")
        }
    }

    /// Chooses a 60 FPS-capable format (prefer 1080p, then any ≥1080p, else the
    /// highest-resolution 60fps format). Falls back silently to the current
    /// format when no 60fps format exists (older devices).
    private func selectBestFormat(for device: AVCaptureDevice) {
        func dims(_ f: AVCaptureDevice.Format) -> (width: Int32, height: Int32) {
            let d = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            return (d.width, d.height)
        }

        let candidates = device.formats.filter { format in
            format.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 60 }
        }
        guard !candidates.isEmpty else { return }

        let preferred =
            candidates.first(where: { dims($0) == (1920, 1080) })
            ?? candidates.first(where: { dims($0).width * dims($0).height >= 1920 * 1080 })
            ?? candidates.max(by: {
                dims($0).width * dims($0).height < dims($1).width * dims($1).height
            })
        guard let preferred = preferred else { return }

        do {
            try device.lockForConfiguration()
            device.activeFormat = preferred
            device.unlockForConfiguration()
            let d = dims(preferred)
            print("🎥 Selected format \(d.width)x\(d.height) @ up to 60 FPS")
        } catch {
            print("❌ Failed to select camera format: \(error)")
        }
    }

    // MARK: - Session Control

    func startSession() {
        sessionQueue.async { [weak self] in
            guard let self = self, !self.captureSession.isRunning else { return }

            self.captureSession.startRunning()

            DispatchQueue.main.async {
                self.isRunning = true
            }

            print("📹 Camera session started")
        }
    }

    func stopSession() {
        sessionQueue.async { [weak self] in
            guard let self = self, self.captureSession.isRunning else { return }

            self.captureSession.stopRunning()

            DispatchQueue.main.async {
                self.isRunning = false
            }

            print("⏸️ Camera session stopped")
        }
    }

    // MARK: - Metal Texture Creation

    private func createMetalTexture(from pixelBuffer: CVPixelBuffer) -> MTLTexture? {
        guard ensureTextureCache() else { return nil }

        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)

        var cvTexture: CVMetalTexture?

        guard let cache = textureCache,
              CVMetalTextureCacheCreateTextureFromImage(
                kCFAllocatorDefault,
                cache,
                pixelBuffer,
                nil,
                .bgra8Unorm,
                width,
                height,
                0,
                &cvTexture
              ) == kCVReturnSuccess else {
            return nil
        }

        return CVMetalTextureGetTexture(cvTexture!)
    }

    // MARK: - Permission Handling

    static func checkPermissions(completion: @escaping (Bool) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            completion(true)

        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    completion(granted)
                }
            }

        default:
            completion(false)
        }
    }
}

// MARK: - AVCaptureVideoDataOutputSampleBufferDelegate

extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return
        }

        let startTime = CFAbsoluteTimeGetCurrent()

        // Create Metal texture from pixel buffer
        let texture = createMetalTexture(from: pixelBuffer)

        // Notify frame capture (filtering happens here, off the main thread)
        onFrameCaptured?(pixelBuffer, texture)

        let frameTime = CFAbsoluteTimeGetCurrent() - startTime
        metalEngine.updatePerformanceMetrics(frameTime: frameTime)
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didDrop sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        print("⚠️ Dropped frame - processing too slow")
    }
}
