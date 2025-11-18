//
//  MetalShaders.swift
//  NeuralVisionPro
//
//  Swift wrapper for Metal shader source code
//

import Foundation

struct MetalShaders {
    static let shaderSource = """
#include <metal_stdlib>
using namespace metal;

// MARK: - Kernel Functions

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

    if (normalize == 1) {
        color = clamp(color, 0.0, 1.0);
    }

    color.rgb = pow(color.rgb, 2.2);
    outputTexture.write(color, gid);
}

kernel void sobelEdgeDetection(
    texture2d<float, access::read> inputTexture [[texture(0)]],
    texture2d<float, access::write> outputTexture [[texture(1)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= inputTexture.get_width() || gid.y >= inputTexture.get_height()) {
        return;
    }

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

    for (int dy = -1; dy <= 1; dy++) {
        for (int dx = -1; dx <= 1; dx++) {
            int2 offset = int2(dx, dy);
            uint2 samplePos = uint2(int2(gid) + offset);

            samplePos.x = clamp(samplePos.x, 0u, inputTexture.get_width() - 1);
            samplePos.y = clamp(samplePos.y, 0u, inputTexture.get_height() - 1);

            float4 sample = inputTexture.read(samplePos);
            float3 intensity = sample.rgb;

            gradientX += intensity * Gx[dy + 1][dx + 1];
            gradientY += intensity * Gy[dy + 1][dx + 1];
        }
    }

    float3 gradient = sqrt(gradientX * gradientX + gradientY * gradientY);
    float magnitude = length(gradient);

    outputTexture.write(float4(magnitude, magnitude, magnitude, 1.0), gid);
}

kernel void gaussianBlur(
    texture2d<float, access::read> inputTexture [[texture(0)]],
    texture2d<float, access::write> outputTexture [[texture(1)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= inputTexture.get_width() || gid.y >= inputTexture.get_height()) {
        return;
    }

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
"""
}
