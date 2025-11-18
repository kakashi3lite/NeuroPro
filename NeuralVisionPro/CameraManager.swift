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

class CameraManager: NSObject, ObservableObject {
    @Published var previewLayer: AVCaptureVideoPreviewLayer?
    @Published var isRunning = false
    @Published var currentTexture: MTLTexture?

    private let captureSession = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.neuralvision.camera", qos: .userInteractive)

    private var videoOutput: AVCaptureVideoDataOutput?
    private var textureCache: CVMetalTextureCache?

    private let metalEngine = MetalEngine.shared

    var onFrameCaptured: ((CVPixelBuffer, MTLTexture?) -> Void)?

    override init() {
        super.init()
        setupTextureCache()
    }

    // MARK: - Setup

    private func setupTextureCache() {
        guard CVMetalTextureCacheCreate(
            kCFAllocatorDefault,
            nil,
            metalEngine.device,
            nil,
            &textureCache
        ) == kCVReturnSuccess else {
            print("❌ Failed to create Metal texture cache")
            return
        }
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
            if connection.isVideoOrientationSupported {
                connection.videoOrientation = .portrait
            }
        }

        captureSession.commitConfiguration()

        // Create preview layer
        DispatchQueue.main.async {
            self.previewLayer = AVCaptureVideoPreviewLayer(session: self.captureSession)
            self.previewLayer?.videoGravity = .resizeAspectFill
        }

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

            // Set frame rate to 60fps if supported
            if let range = device.activeFormat.videoSupportedFrameRateRanges.first,
               range.maxFrameRate >= 60 {
                device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 60)
                device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 60)
            }

            device.unlockForConfiguration()
        } catch {
            print("❌ Failed to configure camera settings: \(error)")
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

        // Update current texture on main thread
        DispatchQueue.main.async {
            self.currentTexture = texture
        }

        // Notify frame capture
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
