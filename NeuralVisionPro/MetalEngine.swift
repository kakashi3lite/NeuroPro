//
//  MetalEngine.swift
//  NeuralVisionPro
//
//  High-performance Metal rendering and compute engine
//

import Foundation
import Metal
import MetalPerformanceShaders
import CoreImage
import Accelerate

class MetalEngine: ObservableObject {
    static let shared = MetalEngine()

    // Metal core components
    private(set) var device: MTLDevice!
    private(set) var commandQueue: MTLCommandQueue!
    private(set) var library: MTLLibrary!

    // Compute pipelines
    private var imagePreprocessPipeline: MTLComputePipelineState!
    private var edgeDetectionPipeline: MTLComputePipelineState!
    private var gaussianBlurPipeline: MTLComputePipelineState!

    // MPS neural network graph
    private var mpsGraph: MPSNNGraph?
    private var imageDescriptor: MPSImageDescriptor!

    // Performance metrics
    @Published var gpuUtilization: Float = 0.0
    @Published var frameTime: Double = 0.0
    @Published var fps: Double = 0.0

    private var performanceMetrics = PerformanceMetrics()

    private init() {}

    func initialize() {
        setupMetal()
        createComputePipelines()
        setupMPSComponents()
        print("🚀 Metal Engine initialized successfully")
        print("   GPU: \(device.name)")
        print("   Max Threadgroup Memory: \(device.maxThreadgroupMemoryLength / 1024) KB")
        print("   MPS Support: \(MPSSupportsMTLDevice(device))")
    }

    // MARK: - Metal Setup

    private func setupMetal() {
        guard let device = MTLCreateSystemDefaultDevice() else {
            fatalError("Metal is not supported")
        }

        self.device = device

        guard let queue = device.makeCommandQueue() else {
            fatalError("Failed to create command queue")
        }

        self.commandQueue = queue

        // Create default library
        guard let library = device.makeDefaultLibrary() else {
            // Library will be created when we add shader files
            print("⚠️ No default library found - shaders will be compiled at runtime")
            return
        }

        self.library = library
    }

    private func createComputePipelines() {
        // Create shader library from source
        let shaderSource = MetalShaders.shaderSource

        do {
            library = try device.makeLibrary(source: shaderSource, options: nil)

            // Image preprocessing pipeline
            if let function = library.makeFunction(name: "imagePreprocessKernel") {
                imagePreprocessPipeline = try device.makeComputePipelineState(function: function)
            }

            // Edge detection pipeline
            if let function = library.makeFunction(name: "sobelEdgeDetection") {
                edgeDetectionPipeline = try device.makeComputePipelineState(function: function)
            }

            // Gaussian blur pipeline
            if let function = library.makeFunction(name: "gaussianBlur") {
                gaussianBlurPipeline = try device.makeComputePipelineState(function: function)
            }

            print("✅ Compute pipelines created successfully")
        } catch {
            print("❌ Failed to create compute pipelines: \(error)")
        }
    }

    private func setupMPSComponents() {
        // Setup image descriptor for neural network processing
        imageDescriptor = MPSImageDescriptor(
            channelFormat: .float16,
            width: 416,  // YOLO input size
            height: 416,
            featureChannels: 3
        )

        // Configure for neural network use
        imageDescriptor.usage = [.shaderRead, .shaderWrite]
    }

    // MARK: - Image Processing

    func preprocessImage(_ texture: MTLTexture, normalized: Bool = true) -> MTLTexture? {
        guard let pipeline = imagePreprocessPipeline else { return nil }

        let outputDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: texture.pixelFormat,
            width: texture.width,
            height: texture.height,
            mipmapped: false
        )
        outputDescriptor.usage = [.shaderRead, .shaderWrite]

        guard let outputTexture = device.makeTexture(descriptor: outputDescriptor) else {
            return nil
        }

        guard let commandBuffer = commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeComputeCommandEncoder() else {
            return nil
        }

        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(texture, index: 0)
        encoder.setTexture(outputTexture, index: 1)

        var params = PreprocessParams(normalize: normalized ? 1 : 0)
        encoder.setBytes(&params, length: MemoryLayout<PreprocessParams>.stride, index: 0)

        // Calculate optimal threadgroup size
        let threadgroupSize = MTLSize(
            width: 16,
            height: 16,
            depth: 1
        )

        let threadgroupCount = MTLSize(
            width: (texture.width + threadgroupSize.width - 1) / threadgroupSize.width,
            height: (texture.height + threadgroupSize.height - 1) / threadgroupSize.height,
            depth: 1
        )

        encoder.dispatchThreadgroups(threadgroupCount, threadsPerThreadgroup: threadgroupSize)
        encoder.endEncoding()

        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        return outputTexture
    }

    func applyEdgeDetection(_ texture: MTLTexture) -> MTLTexture? {
        guard let pipeline = edgeDetectionPipeline else { return nil }

        let outputDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: texture.pixelFormat,
            width: texture.width,
            height: texture.height,
            mipmapped: false
        )
        outputDescriptor.usage = [.shaderRead, .shaderWrite]

        guard let outputTexture = device.makeTexture(descriptor: outputDescriptor),
              let commandBuffer = commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeComputeCommandEncoder() else {
            return nil
        }

        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(texture, index: 0)
        encoder.setTexture(outputTexture, index: 1)

        let threadgroupSize = MTLSize(width: 16, height: 16, depth: 1)
        let threadgroupCount = MTLSize(
            width: (texture.width + 15) / 16,
            height: (texture.height + 15) / 16,
            depth: 1
        )

        encoder.dispatchThreadgroups(threadgroupCount, threadsPerThreadgroup: threadgroupSize)
        encoder.endEncoding()

        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        return outputTexture
    }

    // MARK: - MPS Neural Network Operations

    func createMPSImageFromTexture(_ texture: MTLTexture) -> MPSImage {
        let descriptor = MPSImageDescriptor(
            channelFormat: .float16,
            width: texture.width,
            height: texture.height,
            featureChannels: 4
        )

        return MPSImage(device: device, imageDescriptor: descriptor)
    }

    func performConvolution(on texture: MTLTexture, kernelSize: Int = 3) -> MTLTexture? {
        guard let commandBuffer = commandQueue.makeCommandBuffer() else { return nil }

        let mpsImage = createMPSImageFromTexture(texture)

        // Create convolution descriptor
        let convDesc = MPSCNNConvolutionDescriptor(
            kernelWidth: kernelSize,
            kernelHeight: kernelSize,
            inputFeatureChannels: 4,
            outputFeatureChannels: 4
        )

        // Create simple identity weights for demonstration
        var weights = [Float](repeating: 0, count: kernelSize * kernelSize * 4 * 4)
        for i in 0..<4 {
            let centerIdx = (kernelSize / 2) * kernelSize + (kernelSize / 2)
            weights[centerIdx * 4 * 4 + i * 4 + i] = 1.0
        }

        let biases = [Float](repeating: 0, count: 4)

        let conv = MPSCNNConvolution(
            device: device,
            weights: MPSCNNConvolutionDataSource(weights: weights, biases: biases, descriptor: convDesc)
        )

        let outputImage = MPSImage(device: device, imageDescriptor: mpsImage.descriptor)
        conv.encode(commandBuffer: commandBuffer, sourceImage: mpsImage, destinationImage: outputImage)

        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        return outputImage.texture
    }

    // MARK: - Performance Monitoring

    func updatePerformanceMetrics(frameTime: Double) {
        DispatchQueue.main.async {
            self.frameTime = frameTime
            self.fps = 1.0 / max(frameTime, 0.001)
            self.gpuUtilization = self.estimateGPUUtilization()
        }
    }

    private func estimateGPUUtilization() -> Float {
        // Estimate based on frame time
        // Target 60 FPS = 16.67ms per frame
        let targetFrameTime = 1.0 / 60.0
        let utilization = min(Float(frameTime / targetFrameTime), 1.0)
        return utilization
    }
}

// MARK: - Supporting Types

struct PreprocessParams {
    var normalize: Int32
}

struct PerformanceMetrics {
    var frameTimeHistory: [Double] = []
    var maxHistorySize: Int = 60

    mutating func addFrameTime(_ time: Double) {
        frameTimeHistory.append(time)
        if frameTimeHistory.count > maxHistorySize {
            frameTimeHistory.removeFirst()
        }
    }

    var averageFrameTime: Double {
        guard !frameTimeHistory.isEmpty else { return 0 }
        return frameTimeHistory.reduce(0, +) / Double(frameTimeHistory.count)
    }
}

// MARK: - MPS Convolution Data Source

class MPSCNNConvolutionDataSource: NSObject, MPSCNNConvolutionDataSource {
    let weights: [Float]
    let biases: [Float]
    let convDescriptor: MPSCNNConvolutionDescriptor

    init(weights: [Float], biases: [Float], descriptor: MPSCNNConvolutionDescriptor) {
        self.weights = weights
        self.biases = biases
        self.convDescriptor = descriptor
        super.init()
    }

    func dataType() -> MPSDataType {
        return .float32
    }

    func descriptor() -> MPSCNNConvolutionDescriptor {
        return convDescriptor
    }

    func weights() -> UnsafeMutableRawPointer {
        return UnsafeMutableRawPointer(mutating: weights)
    }

    func biasTerms() -> UnsafeMutablePointer<Float>? {
        return UnsafeMutablePointer(mutating: biases)
    }

    func load() -> Bool {
        return true
    }

    func purge() {
        // Cleanup if needed
    }

    func label() -> String? {
        return "Custom Convolution"
    }
}
