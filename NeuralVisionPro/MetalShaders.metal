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

    // Gaussian kernel (5x5)
    const float kernel[5][5] = {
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
            color += sample * kernel[dy + 2][dx + 2];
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
