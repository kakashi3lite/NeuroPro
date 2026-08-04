//
//  MetalEngine.swift
//  NeuralVisionPro
//
//  High-performance Metal rendering and compute engine
//

import Accelerate
import CoreImage
import Foundation
import Metal
import MetalPerformanceShaders
import QuartzCore

#if !targetEnvironment(simulator)
  import MetalFX
#endif

class MetalEngine: ObservableObject {
  static let shared = MetalEngine()

  // Metal core components (created in initialize(); safe optionals, no fatalError)
  private(set) var device: MTLDevice?
  private(set) var commandQueue: MTLCommandQueue?
  private(set) var library: MTLLibrary?

  // Compute pipelines (compiled from MetalShaders.metal via the default library)
  private var imagePreprocessPipeline: MTLComputePipelineState?
  private var edgeDetectionPipeline: MTLComputePipelineState?
  private var gaussianBlurPipeline: MTLComputePipelineState?
  private var downsamplePipeline: MTLComputePipelineState?
  private var styleTransferPipeline: MTLComputePipelineState?
  private var previewRenderPipeline: MTLRenderPipelineState?
  private var clearOverlayTexture: MTLTexture?

  // MPS neural network image descriptor
  private var imageDescriptor: MPSImageDescriptor?

  // Operational state (UI-visible, replaces fatalError-based failure handling)
  @Published var isOperational: Bool = false
  @Published var errorMessage: String?

  // Performance metrics
  @Published var gpuUtilization: Float = 0.0
  @Published var frameTime: Double = 0.0
  @Published var fps: Double = 0.0

  // Hardware capability flags
  private(set) var supportsAppleGPUFamily7 = false  // A12+

  // Real GPU utilization (MTLCounterSampleBuffer); falls back to a frame-time
  // estimate when the device doesn't expose the timestamp counter set.
  private var timestampCounterBuffer: MTLCounterSampleBuffer?
  private var usesRealGPUCounters = false
  private var gpuTimeHistory: [Double] = []
  private let gpuTimeHistoryLimit = 30

  // MetalFX spatial upscaling (device only; the simulator SDK has no MetalFX,
  // so metalFXAvailable is always false there)
  private(set) var metalFXAvailable = false

  #if !targetEnvironment(simulator)
    private var spatialScaler: (any MTLFXSpatialScaler)?
    private var metalFXRenderSize: (width: Int, height: Int)?
    private var metalFXOutputSize: (width: Int, height: Int)?
    private var renderSizeTexture: MTLTexture?
    private var metalFXOutputTexture: MTLTexture?
  #endif

  private var didInitialize = false

  private init() {}

  // MARK: - Initialization

  /// Idempotent. Safe to call more than once (e.g. from `.onAppear`).
  func initialize() {
    guard !didInitialize else { return }
    didInitialize = true

    guard setupMetal() else {
      publishError("Metal is unavailable; the app cannot process frames.")
      return
    }

    createComputePipelines()
    setupMPSComponents()
    clearOverlayTexture = makeClearOverlayTexture()
    // Real GPU utilization via MTLCounterSampleBuffer is DISABLED: sampling the
    // timestamp counter set triggers MTLReportFailure (SIGABRT) on the A17 Pro
    // at encoder.sampleCounters — crashing every GPU path. GPU% falls back to
    // the frame-time estimate until the counter integration is re-validated
    // on-device.
    // setupGPUCounters()

    if let device = device {
      supportsAppleGPUFamily7 = device.supportsFamily(.apple7)
    }

    isOperational = true
    print("🚀 Metal Engine initialized successfully")
    if let device = device {
      print("   GPU: \(device.name)")
      print("   Max Threadgroup Memory: \(device.maxThreadgroupMemoryLength / 1024) KB")
      print("   MPS Support: \(MPSSupportsMTLDevice(device))")
      print("   Apple GPU Family 7 (A12+): \(supportsAppleGPUFamily7)")
    }
  }

  /// Creates device, command queue, and the default (compile-time validated) shader library.
  private func setupMetal() -> Bool {
    guard let device = MTLCreateSystemDefaultDevice() else {
      publishError("Metal is not supported on this device.")
      return false
    }
    self.device = device

    guard let queue = device.makeCommandQueue() else {
      publishError("Failed to create Metal command queue.")
      return false
    }
    self.commandQueue = queue

    // Shaders are compiled at build time from MetalShaders.metal.
    guard let library = device.makeDefaultLibrary() else {
      publishError(
        "No default Metal library found. Ensure MetalShaders.metal is in the target's Compile Sources."
      )
      return false
    }
    self.library = library
    return true
  }

  private func createComputePipelines() {
    guard let library = library else {
      publishError("Metal library unavailable; cannot compile compute pipelines.")
      return
    }

    imagePreprocessPipeline = makePipeline(
      function: library.makeFunction(name: "imagePreprocessKernel"))
    edgeDetectionPipeline = makePipeline(function: library.makeFunction(name: "sobelEdgeDetection"))
    gaussianBlurPipeline = makePipeline(function: library.makeFunction(name: "gaussianBlur"))
    downsamplePipeline = makePipeline(function: library.makeFunction(name: "bilinearDownsample"))
    styleTransferPipeline = makePipeline(
      function: library.makeFunction(name: "styleTransferKernel"))
    previewRenderPipeline = makeRenderPipeline()

    if imagePreprocessPipeline == nil || edgeDetectionPipeline == nil || gaussianBlurPipeline == nil
    {
      publishError("One or more compute pipelines failed to compile from the default library.")
    } else {
      print("✅ Compute pipelines created successfully (default library)")
    }
  }

  private func makePipeline(function: MTLFunction?) -> MTLComputePipelineState? {
    guard let function = function, let device = device else { return nil }
    return try? device.makeComputePipelineState(function: function)
  }

  private func makeRenderPipeline() -> MTLRenderPipelineState? {
    guard let library = library,
      let device = device,
      let vertex = library.makeFunction(name: "previewVertex"),
      let fragment = library.makeFunction(name: "previewFragment")
    else { return nil }

    let descriptor = MTLRenderPipelineDescriptor()
    descriptor.vertexFunction = vertex
    descriptor.fragmentFunction = fragment
    descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
    return try? device.makeRenderPipelineState(descriptor: descriptor)
  }

  /// A 1×1 zero texture used as a no-op overlay when no mask is active.
  private func makeClearOverlayTexture() -> MTLTexture? {
    guard let device = device else { return nil }
    let descriptor = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: .r8Unorm, width: 1, height: 1, mipmapped: false)
    descriptor.usage = [.shaderRead]
    return device.makeTexture(descriptor: descriptor)  // zero-filled → no tint
  }

  /// Draws `texture` fullscreen into a drawable (used by the Metal preview).
  /// Aspect-fill cropping is handled in the fragment shader. An optional
  /// grayscale `overlay` (e.g. segmentation mask) is tinted with `overlayColor`
  /// at `overlayOpacity`.
  func render(
    _ texture: MTLTexture,
    overlay: MTLTexture? = nil,
    overlayColor: simd_float4 = simd_float4(0.91, 0.49, 0.24, 1.0),
    overlayOpacity: Float = 0.0,
    into drawable: CAMetalDrawable,
    commandBuffer: MTLCommandBuffer
  ) {
    guard let pipeline = previewRenderPipeline else { return }

    let descriptor = MTLRenderPassDescriptor()
    descriptor.colorAttachments[0].texture = drawable.texture
    descriptor.colorAttachments[0].loadAction = .clear
    descriptor.colorAttachments[0].storeAction = .store
    descriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)

    guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else {
      return
    }
    encoder.setRenderPipelineState(pipeline)
    encoder.setFragmentTexture(texture, index: 0)
    // Always bind an overlay texture; opacity 0 makes it a no-op.
    encoder.setFragmentTexture(overlay ?? clearOverlayTexture ?? texture, index: 1)

    var viewport = simd_float2(Float(drawable.texture.width), Float(drawable.texture.height))
    encoder.setFragmentBytes(&viewport, length: MemoryLayout<simd_float2>.stride, index: 0)
    var texSize = simd_float2(Float(texture.width), Float(texture.height))
    encoder.setFragmentBytes(&texSize, length: MemoryLayout<simd_float2>.stride, index: 1)
    var tint = overlayColor
    encoder.setFragmentBytes(&tint, length: MemoryLayout<simd_float4>.stride, index: 2)
    var opacity = overlayOpacity
    encoder.setFragmentBytes(&opacity, length: MemoryLayout<Float>.stride, index: 3)

    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    encoder.endEncoding()
  }

  // MARK: - GPU Counters (real utilization)

  private func setupGPUCounters() {
    guard let device = device,
      let counterSets = device.counterSets,
      let timestampSet = counterSets.first(where: {
        $0.name == MTLCommonCounterSet.timestamp.rawValue
      })
    else {
      print("⚠️ GPU timestamp counter set unsupported; using frame-time estimate")
      return
    }

    let descriptor = MTLCounterSampleBufferDescriptor()
    descriptor.counterSet = timestampSet
    descriptor.storageMode = .shared
    descriptor.sampleCount = 2
    descriptor.label = "NeuroPro GPU Frame Timestamps"

    do {
      timestampCounterBuffer = try device.makeCounterSampleBuffer(descriptor: descriptor)
      usesRealGPUCounters = true
      print("✅ Real GPU utilization enabled (MTLCounterSampleBuffer)")
    } catch {
      print("⚠️ Failed to create GPU counter sample buffer: \(error)")
    }
  }

  private func sampleGPU(_ encoder: MTLComputeCommandEncoder, at index: Int) {
    guard let buffer = timestampCounterBuffer else { return }
    encoder.sampleCounters(sampleBuffer: buffer, sampleIndex: index, barrier: false)
  }

  /// Resolves the two GPU timestamp samples captured around a compute pass and
  /// converts them to CPU time to derive real GPU utilization.
  private func resolveGPUUtilization() {
    guard usesRealGPUCounters,
      let buffer = timestampCounterBuffer,
      let device = device,
      let data = try? buffer.resolveCounterRange(0..<2)
    else {
      return
    }

    let timestampStride = MemoryLayout<MTLTimestamp>.stride
    guard data.count >= 2 * timestampStride else { return }

    let gpuStart = data.withUnsafeBytes { $0.load(fromByteOffset: 0, as: MTLTimestamp.self) }
    let gpuEnd = data.withUnsafeBytes {
      $0.load(fromByteOffset: timestampStride, as: MTLTimestamp.self)
    }

    // Map the GPU timebase onto the CPU timebase (Apple's documented conversion).
    // Note: this SDK's Swift overlay exposes `sampleTimestamps()` returning
    // `(cpu: MTLTimestamp, gpu: MTLTimestamp)`.
    let timestamps = device.sampleTimestamps()
    let cpuNow = timestamps.cpu
    let gpuNow = timestamps.gpu
    guard gpuNow > 0 else { return }

    let scale = Double(cpuNow) / Double(gpuNow)
    let gpuDuration = max((Double(gpuEnd) - Double(gpuStart)) * scale, 0) / 1_000_000_000.0

    gpuTimeHistory.append(gpuDuration)
    if gpuTimeHistory.count > gpuTimeHistoryLimit {
      gpuTimeHistory.removeFirst()
    }

    let average = gpuTimeHistory.reduce(0, +) / Double(gpuTimeHistory.count)
    let frameBudget = 1.0 / 60.0
    let utilization = Float(min(average / frameBudget, 1.0))

    DispatchQueue.main.async {
      self.gpuUtilization = utilization
    }
  }

  private func setupMPSComponents() {
    let descriptor = MPSImageDescriptor(
      channelFormat: .float16,
      width: 416,  // YOLO input size
      height: 416,
      featureChannels: 3
    )
    descriptor.usage = [.shaderRead, .shaderWrite]
    imageDescriptor = descriptor
  }

  // MARK: - Image Processing

  func preprocessImage(_ texture: MTLTexture, normalized: Bool = true) -> MTLTexture? {
    guard let pipeline = imagePreprocessPipeline else { return nil }

    guard let outputTexture = makeOutputTexture(from: texture),
      let commandBuffer = commandQueue?.makeCommandBuffer(),
      let encoder = commandBuffer.makeComputeCommandEncoder()
    else {
      return nil
    }

    encoder.setComputePipelineState(pipeline)
    encoder.setTexture(texture, index: 0)
    encoder.setTexture(outputTexture, index: 1)

    var params = PreprocessParams(normalize: normalized ? 1 : 0)
    encoder.setBytes(&params, length: MemoryLayout<PreprocessParams>.stride, index: 0)

    sampleGPU(encoder, at: 0)
    dispatch2D(encoder, pipeline: pipeline, width: texture.width, height: texture.height)
    sampleGPU(encoder, at: 1)

    encoder.endEncoding()
    commandBuffer.commit()
    // No waitUntilCompleted — the preview render reads this texture in a later
    // command buffer on the same queue (execution order is preserved).
    resolveGPUUtilization()

    return outputTexture
  }

  func applyEdgeDetection(_ texture: MTLTexture) -> MTLTexture? {
    guard let pipeline = edgeDetectionPipeline else { return nil }

    guard let outputTexture = makeOutputTexture(from: texture),
      let commandBuffer = commandQueue?.makeCommandBuffer(),
      let encoder = commandBuffer.makeComputeCommandEncoder()
    else {
      return nil
    }

    encoder.setComputePipelineState(pipeline)
    encoder.setTexture(texture, index: 0)
    encoder.setTexture(outputTexture, index: 1)

    sampleGPU(encoder, at: 0)
    dispatch2D(encoder, pipeline: pipeline, width: texture.width, height: texture.height)
    sampleGPU(encoder, at: 1)

    encoder.endEncoding()
    commandBuffer.commit()
    // No waitUntilCompleted — the preview render reads this texture in a later
    // command buffer on the same queue (execution order is preserved).
    resolveGPUUtilization()

    return outputTexture
  }

  /// Gaussian blur. `radius` matches the `.metal` kernel's `constant float &radius` signature.
  func applyGaussianBlur(_ texture: MTLTexture, radius: Float = 2.0) -> MTLTexture? {
    guard let pipeline = gaussianBlurPipeline else { return nil }

    guard let outputTexture = makeOutputTexture(from: texture),
      let commandBuffer = commandQueue?.makeCommandBuffer(),
      let encoder = commandBuffer.makeComputeCommandEncoder()
    else {
      return nil
    }

    encoder.setComputePipelineState(pipeline)
    encoder.setTexture(texture, index: 0)
    encoder.setTexture(outputTexture, index: 1)

    var radius = radius
    encoder.setBytes(&radius, length: MemoryLayout<Float>.stride, index: 0)

    sampleGPU(encoder, at: 0)
    dispatch2D(encoder, pipeline: pipeline, width: texture.width, height: texture.height)
    sampleGPU(encoder, at: 1)

    encoder.endEncoding()
    commandBuffer.commit()
    // No waitUntilCompleted — the preview render reads this texture in a later
    // command buffer on the same queue (execution order is preserved).
    resolveGPUUtilization()

    return outputTexture
  }

  // MARK: - Dispatch Helpers

  /// Device-optimal threadgroup sizing using `threadExecutionWidth` and
  /// `maxTotalThreadsPerThreadgroup`, with non-uniform `dispatchThreads`.
  private func dispatch2D(
    _ encoder: MTLComputeCommandEncoder,
    pipeline: MTLComputePipelineState,
    width: Int,
    height: Int
  ) {
    let executionWidth = pipeline.threadExecutionWidth
    let maxThreads = pipeline.maxTotalThreadsPerThreadgroup
    let threadgroupWidth = min(executionWidth, maxThreads)
    let threadgroupHeight = max(maxThreads / threadgroupWidth, 1)

    let threadgroupSize = MTLSize(
      width: threadgroupWidth,
      height: threadgroupHeight,
      depth: 1
    )

    encoder.dispatchThreads(
      MTLSize(width: width, height: height, depth: 1),
      threadsPerThreadgroup: threadgroupSize
    )
  }

  /// Reused intermediate textures so the hot path never allocates a fresh
  /// texture per frame. Per-frame `makeTexture` + `waitUntilCompleted` stalled
  /// the capture queue and inflated frame time at 60fps. Keyed by size+pixel
  /// format with a small ring (3 slots) so multi-pass chains never alias.
  /// Access is serialized on the capture queue.
  private struct ScratchSlot {
    var textures: [MTLTexture] = []
    var cursor = 0
  }
  private var scratchPool: [String: ScratchSlot] = [:]

  private func scratchTexture(width: Int, height: Int, pixelFormat: MTLPixelFormat) -> MTLTexture? {
    let key = "\(width)x\(height)-\(pixelFormat.rawValue)"
    var slot = scratchPool[key] ?? ScratchSlot()
    if slot.cursor >= slot.textures.count {
      let descriptor = MTLTextureDescriptor.texture2DDescriptor(
        pixelFormat: pixelFormat, width: width, height: height, mipmapped: false)
      descriptor.usage = [.shaderRead, .shaderWrite]
      guard let texture = device?.makeTexture(descriptor: descriptor) else { return nil }
      slot.textures.append(texture)
    }
    let texture = slot.textures[slot.cursor]
    slot.cursor = (slot.cursor + 1) % 3
    scratchPool[key] = slot
    return texture
  }

  private func makeOutputTexture(from texture: MTLTexture) -> MTLTexture? {
    scratchTexture(width: texture.width, height: texture.height, pixelFormat: texture.pixelFormat)
  }

  /// Copies a texture into an engine-owned texture. Camera textures wrap
  /// recycled CVPixelBuffers that are invalid outside the capture callback —
  /// copying makes the result safe to render at any later time.
  func copyTexture(_ texture: MTLTexture) -> MTLTexture? {
    guard let output = makeOutputTexture(from: texture),
      let commandQueue = commandQueue,
      let commandBuffer = commandQueue.makeCommandBuffer(),
      let blit = commandBuffer.makeBlitCommandEncoder()
    else { return nil }

    blit.copy(
      from: texture,
      sourceSlice: 0,
      sourceLevel: 0,
      sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
      sourceSize: MTLSize(width: texture.width, height: texture.height, depth: 1),
      to: output,
      destinationSlice: 0,
      destinationLevel: 0,
      destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0)
    )
    blit.endEncoding()
    // No waitUntilCompleted: the subsequent render commits to the SAME command
    // queue, so the GPU executes this blit before the render reads it. Avoiding
    // the sync keeps the capture queue from stalling at 60fps.
    commandBuffer.commit()
    return output
  }

  /// Applies the on-device style-transfer stylization (compute shader).
  func applyStyleTransfer(_ texture: MTLTexture) -> MTLTexture? {
    guard let pipeline = styleTransferPipeline,
      let outputTexture = makeOutputTexture(from: texture),
      let commandBuffer = commandQueue?.makeCommandBuffer(),
      let encoder = commandBuffer.makeComputeCommandEncoder()
    else { return nil }

    encoder.setComputePipelineState(pipeline)
    encoder.setTexture(texture, index: 0)
    encoder.setTexture(outputTexture, index: 1)

    sampleGPU(encoder, at: 0)
    dispatch2D(encoder, pipeline: pipeline, width: texture.width, height: texture.height)
    sampleGPU(encoder, at: 1)

    encoder.endEncoding()
    commandBuffer.commit()
    // No waitUntilCompleted — the preview render reads this texture in a later
    // command buffer on the same queue (execution order is preserved).
    resolveGPUUtilization()

    return outputTexture
  }

  // MARK: - Filter API

  /// Applies `filter` to `texture`. When `performanceMode` is true and the
  /// device supports MetalFX, the filter runs at half resolution and the result
  /// is upscaled to full resolution (≈50% GPU savings, minimal quality loss).
  func applyFilter(_ filter: MetalEngineFilter, to texture: MTLTexture, performanceMode: Bool)
    -> MTLTexture?
  {
    #if !targetEnvironment(simulator)
      if performanceMode, metalFXAvailable {
        _ = setupMetalFX(inputSize: (texture.width, texture.height))
        return renderPerformanceFrame(from: texture, filter: filter)
      }
    #endif
    return applyFilterDirect(filter, to: texture)
  }

  /// Full-resolution filter path (used directly when MetalFX is unavailable).
  func applyFilterDirect(_ filter: MetalEngineFilter, to texture: MTLTexture) -> MTLTexture? {
    switch filter {
    case .none:
      return texture
    case .preprocess:
      return preprocessImage(texture)
    case .edgeDetection:
      return applyEdgeDetection(texture)
    case .gaussianBlur:
      return applyGaussianBlur(texture)
    }
  }

  #if !targetEnvironment(simulator)

    /// Creates (or reconfigures) the MetalFX spatial scaler for `inputSize`.
    /// Render resolution is 50% of the input; output matches the input size.
    @discardableResult
    func setupMetalFX(inputSize: (width: Int, height: Int)) -> Bool {
      guard let device = device,
        MTLFXSpatialScalerDescriptor.supportsDevice(device)
      else {
        metalFXAvailable = false
        return false
      }

      // Already configured for this size?
      if metalFXOutputSize?.width == inputSize.width, metalFXOutputSize?.height == inputSize.height,
        spatialScaler != nil
      {
        return true
      }

      let renderWidth = max(inputSize.width / 2, 1)
      let renderHeight = max(inputSize.height / 2, 1)

      let descriptor = MTLFXSpatialScalerDescriptor()
      descriptor.colorTextureFormat = .rgba16Float
      descriptor.outputTextureFormat = .rgba16Float
      descriptor.inputWidth = renderWidth
      descriptor.inputHeight = renderHeight
      descriptor.outputWidth = inputSize.width
      descriptor.outputHeight = inputSize.height
      descriptor.colorProcessingMode = .perceptual

      guard let scaler = descriptor.makeSpatialScaler(device: device) else {
        metalFXAvailable = false
        print("❌ MetalFX: failed to create spatial scaler")
        return false
      }

      let renderDescriptor = MTLTextureDescriptor.texture2DDescriptor(
        pixelFormat: .rgba16Float, width: renderWidth, height: renderHeight, mipmapped: false)
      renderDescriptor.usage = [.shaderRead, .shaderWrite]
      guard let renderTexture = device.makeTexture(descriptor: renderDescriptor) else {
        metalFXAvailable = false
        return false
      }

      // MetalFX requires a private-storage output texture.
      let outputDescriptor = MTLTextureDescriptor.texture2DDescriptor(
        pixelFormat: .rgba16Float, width: inputSize.width, height: inputSize.height,
        mipmapped: false)
      outputDescriptor.usage = scaler.outputTextureUsage
      outputDescriptor.storageMode = .private
      guard let outputTexture = device.makeTexture(descriptor: outputDescriptor) else {
        metalFXAvailable = false
        return false
      }

      spatialScaler = scaler
      metalFXRenderSize = (renderWidth, renderHeight)
      metalFXOutputSize = inputSize
      renderSizeTexture = renderTexture
      metalFXOutputTexture = outputTexture
      metalFXAvailable = true

      print(
        "🚀 MetalFX spatial upscaling enabled: \(renderWidth)x\(renderHeight) → \(inputSize.width)x\(inputSize.height)"
      )
      return true
    }

    /// Performance Mode pipeline: downsample → filter at render resolution →
    /// MetalFX upscale to full resolution.
    func renderPerformanceFrame(from texture: MTLTexture, filter: MetalEngineFilter) -> MTLTexture?
    {
      guard metalFXAvailable,
        let spatialScaler = spatialScaler,
        let renderTexture = renderSizeTexture,
        let outputTexture = metalFXOutputTexture,
        let downsamplePipeline = downsamplePipeline,
        let commandQueue = commandQueue,
        let commandBuffer = commandQueue.makeCommandBuffer()
      else {
        return applyFilterDirect(filter, to: texture)
      }

      let renderWidth = renderTexture.width
      let renderHeight = renderTexture.height

      // 1. Downsample the full-resolution frame → render-size RGBA16F
      guard let encoder = commandBuffer.makeComputeCommandEncoder() else {
        return applyFilterDirect(filter, to: texture)
      }
      encoder.setComputePipelineState(downsamplePipeline)
      encoder.setTexture(texture, index: 0)
      encoder.setTexture(renderTexture, index: 1)
      dispatch2D(encoder, pipeline: downsamplePipeline, width: renderWidth, height: renderHeight)
      encoder.endEncoding()

      // 2. Run the filter at render resolution (encoders within one command
      //    buffer execute in order, so reading+writing renderTexture is safe)
      guard
        encodeFilter(
          filter, input: renderTexture, output: renderTexture, commandBuffer: commandBuffer)
      else {
        return applyFilterDirect(filter, to: texture)
      }

      // 3. MetalFX spatial upscale to full resolution
      spatialScaler.colorTexture = renderTexture
      spatialScaler.inputContentWidth = renderWidth
      spatialScaler.inputContentHeight = renderHeight
      spatialScaler.outputTexture = outputTexture
      spatialScaler.encode(commandBuffer: commandBuffer)
      commandBuffer.commit()
      commandBuffer.waitUntilCompleted()
      resolveGPUUtilization()

      return outputTexture
    }

    /// Encodes a single compute pass for `filter` (input → output, same size).
    private func encodeFilter(
      _ filter: MetalEngineFilter,
      input: MTLTexture,
      output: MTLTexture,
      commandBuffer: MTLCommandBuffer
    ) -> Bool {
      switch filter {
      case .none:
        return true

      case .preprocess:
        guard let pipeline = imagePreprocessPipeline,
          let encoder = commandBuffer.makeComputeCommandEncoder()
        else { return false }
        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(input, index: 0)
        encoder.setTexture(output, index: 1)
        var params = PreprocessParams(normalize: 1)
        encoder.setBytes(&params, length: MemoryLayout<PreprocessParams>.stride, index: 0)
        dispatch2D(encoder, pipeline: pipeline, width: output.width, height: output.height)
        encoder.endEncoding()
        return true

      case .edgeDetection:
        guard let pipeline = edgeDetectionPipeline,
          let encoder = commandBuffer.makeComputeCommandEncoder()
        else { return false }
        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(input, index: 0)
        encoder.setTexture(output, index: 1)
        dispatch2D(encoder, pipeline: pipeline, width: output.width, height: output.height)
        encoder.endEncoding()
        return true

      case .gaussianBlur:
        guard let pipeline = gaussianBlurPipeline,
          let encoder = commandBuffer.makeComputeCommandEncoder()
        else { return false }
        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(input, index: 0)
        encoder.setTexture(output, index: 1)
        var radius: Float = 2.0
        encoder.setBytes(&radius, length: MemoryLayout<Float>.stride, index: 0)
        dispatch2D(encoder, pipeline: pipeline, width: output.width, height: output.height)
        encoder.endEncoding()
        return true
      }
    }

  #endif

  // MARK: - MPS Neural Network Operations

  func createMPSImageFromTexture(_ texture: MTLTexture) -> MPSImage? {
    guard let device = device else { return nil }
    let descriptor = MPSImageDescriptor(
      channelFormat: .float16,
      width: texture.width,
      height: texture.height,
      featureChannels: 4
    )
    return MPSImage(device: device, imageDescriptor: descriptor)
  }

  func performConvolution(on texture: MTLTexture, kernelSize: Int = 3) -> MTLTexture? {
    guard let device = device,
      let commandQueue = commandQueue,
      let commandBuffer = commandQueue.makeCommandBuffer(),
      let mpsImage = createMPSImageFromTexture(texture)
    else {
      return nil
    }

    let convDesc = MPSCNNConvolutionDescriptor(
      kernelWidth: kernelSize,
      kernelHeight: kernelSize,
      inputFeatureChannels: 4,
      outputFeatureChannels: 4
    )

    // Simple identity kernel for demonstration
    var weights = [Float](repeating: 0, count: kernelSize * kernelSize * 4 * 4)
    let centerIdx = (kernelSize / 2) * kernelSize + (kernelSize / 2)
    for i in 0..<4 {
      weights[centerIdx * 4 * 4 + i * 4 + i] = 1.0
    }

    let biases = [Float](repeating: 0, count: 4)
    let dataSource = NeuroProConvolutionDataSource(
      weights: weights, biases: biases, descriptor: convDesc)
    let conv = MPSCNNConvolution(device: device, weights: dataSource)

    let outputDescriptor = MPSImageDescriptor(
      channelFormat: .float16,
      width: texture.width,
      height: texture.height,
      featureChannels: 4
    )
    // Destination must be writable or MPS aborts during encode.
    outputDescriptor.usage = [.shaderRead, .shaderWrite]
    let outputImage = MPSImage(device: device, imageDescriptor: outputDescriptor)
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
      if !self.usesRealGPUCounters {
        self.gpuUtilization = self.estimateGPUUtilization()
      }
    }
  }

  private func estimateGPUUtilization() -> Float {
    // Estimate based on frame time relative to the 60 FPS target (16.67ms)
    let targetFrameTime = 1.0 / 60.0
    return min(Float(frameTime / targetFrameTime), 1.0)
  }

  private func publishError(_ message: String) {
    print("❌ MetalEngine: \(message)")
    DispatchQueue.main.async {
      self.errorMessage = message
      self.isOperational = false
    }
  }
}

// MARK: - Supporting Types

/// The built-in Metal compute filters that can run at full or reduced
/// (MetalFX-upscaled) resolution.
enum MetalEngineFilter {
  case none
  case preprocess
  case edgeDetection
  case gaussianBlur
}

struct PreprocessParams {
  var normalize: Int32
}

// MARK: - MPS Convolution Data Source

/// Memory-safe `MPSCNNConvolutionDataSource`-conforming class backed by `Data`.
/// NOTE: deliberately NOT named `MPSCNNConvolutionDataSource` — that name
/// shadows the MetalPerformanceShaders protocol and breaks the inheritance
/// clause. `Data` keeps a stable copy for the entire lifetime of this object,
/// unlike the previous implementation which returned a pointer into a Swift
/// `Array` that could dangle after deallocation.
final class NeuroProConvolutionDataSource: NSObject, MPSCNNConvolutionDataSource {
  private let weightsData: Data
  private let biasesData: Data
  private let convDescriptor: MPSCNNConvolutionDescriptor

  init(weights: [Float], biases: [Float], descriptor: MPSCNNConvolutionDescriptor) {
    self.weightsData = weights.withUnsafeBytes { Data($0) }
    self.biasesData = biases.withUnsafeBytes { Data($0) }
    self.convDescriptor = descriptor
    super.init()
  }

  // MARK: NSCopying

  /// Instances are immutable (Data-backed storage), so the copy is self.
  func copy(with zone: NSZone? = nil) -> Any {
    return self
  }

  func dataType() -> MPSDataType {
    return .float32
  }

  func descriptor() -> MPSCNNConvolutionDescriptor {
    return convDescriptor
  }

  func weights() -> UnsafeMutableRawPointer {
    return UnsafeMutableRawPointer(mutating: (weightsData as NSData).bytes)
  }

  func biasTerms() -> UnsafeMutablePointer<Float>? {
    return UnsafeMutablePointer<Float>(
      mutating: (biasesData as NSData).bytes.assumingMemoryBound(to: Float.self)
    )
  }

  func load() -> Bool {
    return true
  }

  func purge() {
    // Data remains resident; reloading is cheap and stable.
  }

  func label() -> String? {
    return "Custom Convolution"
  }
}
