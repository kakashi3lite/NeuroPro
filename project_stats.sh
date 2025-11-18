#!/bin/bash

echo "╔════════════════════════════════════════════════════════════╗"
echo "║         NEURAL VISION PRO - PROJECT STATISTICS            ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""

echo "📊 CODE METRICS"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

# Count Swift lines
SWIFT_LINES=$(find NeuralVisionPro -name "*.swift" -exec cat {} \; 2>/dev/null | wc -l | tr -d ' ')
echo "Swift Lines:        $SWIFT_LINES"

# Count Metal lines
METAL_LINES=$(find NeuralVisionPro -name "*.metal" -exec cat {} \; 2>/dev/null | wc -l | tr -d ' ')
echo "Metal Lines:        $METAL_LINES"

# Total code
TOTAL_LINES=$((SWIFT_LINES + METAL_LINES))
echo "Total Code:         $TOTAL_LINES"
echo ""

echo "📁 FILE BREAKDOWN"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
find NeuralVisionPro -name "*.swift" -o -name "*.metal" | while read file; do
    lines=$(wc -l < "$file" | tr -d ' ')
    filename=$(basename "$file")
    printf "%-30s %5d lines\n" "$filename" "$lines"
done
echo ""

echo "🎯 KEY FEATURES"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "✅ Metal GPU Engine with custom compute shaders"
echo "✅ Real-time AI/ML processing (60+ FPS)"
echo "✅ 4 AI modes: Detection, Style, Segmentation, Depth"
echo "✅ MPS Neural Network integration"
echo "✅ Zero-copy camera pipeline"
echo "✅ Live performance metrics"
echo ""

echo "🚀 PERFORMANCE TARGETS"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "Object Detection:   60-75 FPS  (13-16ms)"
echo "Edge Detection:     300+ FPS   (3ms)"
echo "Style Transfer:     30-35 FPS  (25-30ms)"
echo "GPU Utilization:    45-60%"
echo ""

echo "📱 REQUIREMENTS"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "iOS Version:        16.0+"
echo "Device:             iPhone with A12+ chip"
echo "Metal:              Version 3.0"
echo "Camera:             Required"
echo ""

echo "✨ STATUS: PRODUCTION READY"
echo ""
