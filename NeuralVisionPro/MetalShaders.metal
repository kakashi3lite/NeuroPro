//
//  MetalShaders.metal
//  NeuralVisionPro
//
//  Custom Metal compute shaders for image processing and ML acceleration
//

#include <metal_stdlib>
using namespace metal;

// MARK: - Kernel Functions

/// Image preprocessing kernel - normalize and convert color spaces
kernel void imagePreprocessKernel(
    texture2d<float, access::read> inputTexture [[texture(0)]],
    texture2d<float, access::write> outputTexture [[texture(1)]],
    constant int &normalize [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= inputTexture.get_width() || gid.y >= inputTexture.get_height()) {
        return;
    }

    float4 color = inputTexture.read(gid);

    // Normalize to [0, 1] if requested
    if (normalize == 1) {
        color = clamp(color, 0.0, 1.0);
    }

    // Apply gamma correction for better perception
    color.rgb = pow(color.rgb, 2.2);

    outputTexture.write(color, gid);
}

/// Sobel edge detection kernel
kernel void sobelEdgeDetection(
    texture2d<float, access::read> inputTexture [[texture(0)]],
    texture2d<float, access::write> outputTexture [[texture(1)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= inputTexture.get_width() || gid.y >= inputTexture.get_height()) {
        return;
    }

    // Sobel kernels
    const float Gx[3][3] = {
        {-1, 0, 1},
        {-2, 0, 2},
        {-1, 0, 1}
    };

    const float Gy[3][3] = {
        {-1, -2, -1},
        { 0,  0,  0},
        { 1,  2,  1}
    };

    float3 gradientX = float3(0.0);
    float3 gradientY = float3(0.0);

    // Apply Sobel operator
    for (int dy = -1; dy <= 1; dy++) {
        for (int dx = -1; dx <= 1; dx++) {
            int2 offset = int2(dx, dy);
            uint2 samplePos = uint2(int2(gid) + offset);

            // Clamp to texture boundaries
            samplePos.x = clamp(samplePos.x, 0u, inputTexture.get_width() - 1);
            samplePos.y = clamp(samplePos.y, 0u, inputTexture.get_height() - 1);

            float4 sample = inputTexture.read(samplePos);
            float3 intensity = sample.rgb;

            gradientX += intensity * Gx[dy + 1][dx + 1];
            gradientY += intensity * Gy[dy + 1][dx + 1];
        }
    }

    // Compute gradient magnitude
    float3 gradient = sqrt(gradientX * gradientX + gradientY * gradientY);
    float magnitude = length(gradient);

    outputTexture.write(float4(magnitude, magnitude, magnitude, 1.0), gid);
}

/// Gaussian blur kernel for image smoothing
kernel void gaussianBlur(
    texture2d<float, access::read> inputTexture [[texture(0)]],
    texture2d<float, access::write> outputTexture [[texture(1)]],
    constant float &radius [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= inputTexture.get_width() || gid.y >= inputTexture.get_height()) {
        return;
    }

    // Gaussian kernel (5x5) — named gaussianKernel because `kernel` is a
    // reserved keyword in Metal Shading Language.
    const float gaussianKernel[5][5] = {
        {1.0/273, 4.0/273, 7.0/273, 4.0/273, 1.0/273},
        {4.0/273, 16.0/273, 26.0/273, 16.0/273, 4.0/273},
        {7.0/273, 26.0/273, 41.0/273, 26.0/273, 7.0/273},
        {4.0/273, 16.0/273, 26.0/273, 16.0/273, 4.0/273},
        {1.0/273, 4.0/273, 7.0/273, 4.0/273, 1.0/273}
    };

    float4 color = float4(0.0);

    for (int dy = -2; dy <= 2; dy++) {
        for (int dx = -2; dx <= 2; dx++) {
            int2 offset = int2(dx, dy);
            uint2 samplePos = uint2(int2(gid) + offset);

            samplePos.x = clamp(samplePos.x, 0u, inputTexture.get_width() - 1);
            samplePos.y = clamp(samplePos.y, 0u, inputTexture.get_height() - 1);

            float4 sample = inputTexture.read(samplePos);
            color += sample * gaussianKernel[dy + 2][dx + 2];
        }
    }

    outputTexture.write(color, gid);
}

/// High-performance bilateral filter for edge-preserving smoothing
kernel void bilateralFilter(
    texture2d<float, access::read> inputTexture [[texture(0)]],
    texture2d<float, access::write> outputTexture [[texture(1)]],
    constant float &spatialSigma [[buffer(0)]],
    constant float &rangeSigma [[buffer(1)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= inputTexture.get_width() || gid.y >= inputTexture.get_height()) {
        return;
    }

    float4 centerColor = inputTexture.read(gid);
    float4 accumColor = float4(0.0);
    float accumWeight = 0.0;

    const int radius = 5;
    const float spatialFactor = -0.5 / (spatialSigma * spatialSigma);
    const float rangeFactor = -0.5 / (rangeSigma * rangeSigma);

    for (int dy = -radius; dy <= radius; dy++) {
        for (int dx = -radius; dx <= radius; dx++) {
            uint2 samplePos = uint2(int2(gid) + int2(dx, dy));

            if (samplePos.x < inputTexture.get_width() &&
                samplePos.y < inputTexture.get_height()) {

                float4 sampleColor = inputTexture.read(samplePos);

                // Spatial weight
                float spatialDist = float(dx * dx + dy * dy);
                float spatialWeight = exp(spatialDist * spatialFactor);

                // Range weight
                float4 colorDiff = sampleColor - centerColor;
                float rangeDist = dot(colorDiff.rgb, colorDiff.rgb);
                float rangeWeight = exp(rangeDist * rangeFactor);

                float weight = spatialWeight * rangeWeight;
                accumColor += sampleColor * weight;
                accumWeight += weight;
            }
        }
    }

    outputTexture.write(accumColor / accumWeight, gid);
}

/// Neural network-style convolution operation
kernel void depthwiseConvolution(
    texture2d<float, access::read> inputTexture [[texture(0)]],
    texture2d<float, access::write> outputTexture [[texture(1)]],
    constant float* weights [[buffer(0)]],
    constant float* biases [[buffer(1)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outputTexture.get_width() || gid.y >= outputTexture.get_height()) {
        return;
    }

    const int kernelSize = 3;
    const int halfKernel = kernelSize / 2;

    float4 result = float4(0.0);

    for (int dy = -halfKernel; dy <= halfKernel; dy++) {
        for (int dx = -halfKernel; dx <= halfKernel; dx++) {
            int2 samplePos = int2(gid) + int2(dx, dy);

            if (samplePos.x >= 0 && samplePos.x < int(inputTexture.get_width()) &&
                samplePos.y >= 0 && samplePos.y < int(inputTexture.get_height())) {

                float4 sample = inputTexture.read(uint2(samplePos));
                int weightIdx = (dy + halfKernel) * kernelSize + (dx + halfKernel);
                result += sample * weights[weightIdx];
            }
        }
    }

    result += biases[0];
    result = max(result, 0.0); // ReLU activation

    outputTexture.write(result, gid);
}

/// Color space conversion: RGB to YCbCr
kernel void rgbToYCbCr(
    texture2d<float, access::read> inputTexture [[texture(0)]],
    texture2d<float, access::write> outputTexture [[texture(1)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= inputTexture.get_width() || gid.y >= inputTexture.get_height()) {
        return;
    }

    float4 rgb = inputTexture.read(gid);

    float y  =  0.299 * rgb.r + 0.587 * rgb.g + 0.114 * rgb.b;
    float cb = -0.169 * rgb.r - 0.331 * rgb.g + 0.500 * rgb.b + 0.5;
    float cr =  0.500 * rgb.r - 0.419 * rgb.g - 0.081 * rgb.b + 0.5;

    outputTexture.write(float4(y, cb, cr, rgb.a), gid);
}

/// Histogram calculation for image analysis
kernel void computeHistogram(
    texture2d<float, access::read> inputTexture [[texture(0)]],
    device atomic_uint* histogram [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= inputTexture.get_width() || gid.y >= inputTexture.get_height()) {
        return;
    }

    float4 color = inputTexture.read(gid);
    float luminance = dot(color.rgb, float3(0.299, 0.587, 0.114));

    uint bin = uint(clamp(luminance, 0.0, 1.0) * 255.0);
    atomic_fetch_add_explicit(&histogram[bin], 1, memory_order_relaxed);
}

/// Bilinear downsample — used by the MetalFX performance pipeline to render
/// filters at reduced resolution before upscaling.
/// Input may be any supported format (e.g. BGRA8); output is typically RGBA16F.
/// This kernel intentionally does NOT use `kernel` as an identifier (reserved
/// keyword in Metal Shading Language).
kernel void bilinearDownsample(
    texture2d<float, access::read> inputTexture [[texture(0)]],
    texture2d<float, access::write> outputTexture [[texture(1)]],
    uint2 gid [[thread_position_in_grid]]
) {
    const uint outWidth = outputTexture.get_width();
    const uint outHeight = outputTexture.get_height();
    if (gid.x >= outWidth || gid.y >= outHeight) {
        return;
    }

    const uint inWidth = inputTexture.get_width();
    const uint inHeight = inputTexture.get_height();

    // Map the output pixel center to source coordinates.
    float2 src = (float2(gid) + 0.5) * (float2(inWidth, inHeight) / float2(outWidth, outHeight)) - 0.5;
    int2 base = int2(floor(src));
    float2 frac = src - float2(base);

    const int2 minCoord = int2(0, 0);
    const int2 maxCoord = int2(int(inWidth) - 1, int(inHeight) - 1);

    uint2 p00 = uint2(clamp(base, minCoord, maxCoord));
    uint2 p10 = uint2(clamp(base + int2(1, 0), minCoord, maxCoord));
    uint2 p01 = uint2(clamp(base + int2(0, 1), minCoord, maxCoord));
    uint2 p11 = uint2(clamp(base + int2(1, 1), minCoord, maxCoord));

    float4 c00 = inputTexture.read(p00);
    float4 c10 = inputTexture.read(p10);
    float4 c01 = inputTexture.read(p01);
    float4 c11 = inputTexture.read(p11);

    float4 top = mix(c00, c10, frac.x);
    float4 bottom = mix(c01, c11, frac.x);
    outputTexture.write(mix(top, bottom, frac.y), gid);
}

// MARK: - Preview Rendering (fullscreen quad)

struct PreviewVertexOut {
    float4 position [[position]];
    float2 uv;
};

/// Fullscreen triangle (3 vertices) for efficient preview rendering.
vertex PreviewVertexOut previewVertex(uint vid [[vertex_id]]) {
    float2 uv = float2(float((vid << 1) & 2), float(vid & 2));
    PreviewVertexOut out;
    out.position = float4(uv * 2.0 - 1.0, 0.0, 1.0);
    // Flip V so the texture samples top-down like the display.
    out.uv = float2(uv.x, 1.0 - uv.y);
    return out;
}

/// Samples the camera/processed texture with aspect-fill (crop) so the feed
/// covers the viewport without distortion.
fragment float4 previewFragment(
    PreviewVertexOut in [[stage_in]],
    texture2d<float> previewTexture [[texture(0)]],
    texture2d<float> overlayTexture [[texture(1)]],
    constant float2 &viewportSize [[buffer(0)]],
    constant float2 &textureSize [[buffer(1)]],
    constant float4 &overlayColor [[buffer(2)]],
    constant float &overlayOpacity [[buffer(3)]]
) {
    constexpr sampler previewSampler(mag_filter::linear, min_filter::linear);

    float textureAspect = textureSize.x / max(textureSize.y, 1.0);
    float viewportAspect = viewportSize.x / max(viewportSize.y, 1.0);
    // Aspect-fill: crop the larger relative dimension.
    float2 scale = (textureAspect > viewportAspect)
        ? float2(viewportAspect / textureAspect, 1.0)
        : float2(1.0, textureAspect / viewportAspect);
    float2 uv = (in.uv - 0.5) * scale + 0.5;

    float4 base = previewTexture.sample(previewSampler, uv);
    // Optional mask overlay (e.g. person-segmentation silhouette). The mask is
    // grayscale; multiplied by opacity (0 → no-op).
    float mask = overlayTexture.sample(previewSampler, uv).r;
    return mix(base, overlayColor, saturate(mask * overlayOpacity));
}

/// Lightweight on-device "style transfer": warm color grade + subtle sharpen.
/// Replaces the previous per-frame MPSCNNConvolution path, which aborted on
/// device via MTLReportFailure (SIGABRT).
/// NOTE: `kernel` is reserved in MSL — local arrays must not use that name.
kernel void styleTransferKernel(
    texture2d<float, access::read> inputTexture [[texture(0)]],
    texture2d<float, access::write> outputTexture [[texture(1)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= inputTexture.get_width() || gid.y >= inputTexture.get_height()) {
        return;
    }

    // 3x3 sharpen
    const float sharpenW[3][3] = {
        {0.0, -1.0, 0.0},
        {-1.0, 5.0, -1.0},
        {0.0, -1.0, 0.0}
    };
    float3 acc = float3(0.0);
    const int2 minCoord = int2(0, 0);
    const int2 maxCoord = int2(int(inputTexture.get_width()) - 1, int(inputTexture.get_height()) - 1);
    for (int dy = -1; dy <= 1; dy++) {
        for (int dx = -1; dx <= 1; dx++) {
            uint2 sp = uint2(clamp(int2(gid) + int2(dx, dy), minCoord, maxCoord));
            acc += inputTexture.read(sp).rgb * sharpenW[dy + 1][dx + 1];
        }
    }

    // Warm film grade
    float3 warm = float3(1.03, 0.99, 0.90);
    outputTexture.write(float4(saturate(acc * warm), 1.0), gid);
}
