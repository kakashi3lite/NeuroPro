# NeuroPro - Brand Identity Guide

## Brand Name

**NeuroPro**

- **Pronunciation**: `/njʊroʊ proʊ/` (NOOR-oh-pro)
- **Tagline**: "AI That Respects Privacy"
- **Full Name**: NeuroPro - Metal-Accelerated AI Vision

---

## Brand Story

NeuroPro represents the convergence of natural intelligence and advanced technology. Like neurons in the human brain processing information locally and privately, NeuroPro performs all AI computations on-device, respecting user privacy while delivering elite performance.

The "Neural" prefix reflects the app's AI capabilities, while "Pro" signifies professional-grade quality and performance.

---

## Visual Identity

### Mossfire Dusk Color System

**Inspiration**:
Warm amber sunset filtering through a moss-covered forest canopy at dusk. This palette embodies:
- 🔥 **Fire**: Innovation, energy, creativity (burnt orange)
- 🌿 **Moss**: Nature, growth, sustainability (forest green)
- 🌑 **Dusk**: Sophistication, depth, focus (charcoal black)

### Primary Colors

```
Mossfire Primary (Burnt Orange)
HEX: #E87D3E
RGB: 232, 125, 62
Usage: Primary CTA buttons, active states, high-confidence detections

Mossfire Secondary (Moss Green)
HEX: #6B8E5A
RGB: 107, 142, 90
Usage: Success states, privacy indicators, nature-inspired elements

Mossfire Tertiary (Forest Shadow)
HEX: #4A5A3F
RGB: 74, 90, 63
Usage: Subtle backgrounds, depth layers, secondary UI elements
```

### Accent Colors

```
Mossfire Accent (Warm Amber)
HEX: #F4A261
RGB: 244, 162, 97
Usage: Highlights, hover states, GPU visualization, warnings

Mossfire Dark (Charcoal Black)
HEX: #1A1D1F
RGB: 26, 29, 31
Usage: Primary background (OLED-optimized), cards, navigation

Mossfire Light (Cream)
HEX: #F5E6D3
RGB: 245, 230, 211
Usage: Light mode text, subtle highlights, contrast
```

### Semantic Colors

```
Success: #6B8E5A (Moss Green)
Warning: #F4A261 (Warm Amber)
Error:   #D94E3E (Burnt Red)
Info:    #5A8E9E (Slate Blue)
```

---

## Logo Concepts

### Primary Logo (To Be Designed)

**Icon Elements**:
- Neural network node structure
- Camera lens aperture
- Metal GPU triangle/tessellation
- Organic flowing shapes (moss-inspired)

**Color Treatment**:
- Gradient: Mossfire Primary → Mossfire Accent
- Depth: Subtle shadow using Mossfire Tertiary
- Style: Modern, geometric with organic curves

### Logo Variations

1. **Full Logo**: Icon + "NeuroPro" wordmark
2. **Icon Only**: For app icon, small spaces
3. **Wordmark Only**: For headers, loading screens
4. **Monochrome**: White on dark, dark on light

---

## Typography

### Font System

**Primary Font**: SF Pro Rounded (iOS System Font)
- **Display**: 34pt, Bold
- **Title**: 24pt, Semibold
- **Headline**: 18pt, Semibold
- **Body**: 16pt, Regular
- **Caption**: 12pt, Medium

**Monospace Font**: SF Mono (for metrics, code)
- **Performance Numbers**: 16pt, Semibold
- **Technical Details**: 14pt, Regular

**Rationale**:
- Native iOS fonts for optimal performance
- Rounded design softens tech aesthetic
- Clear hierarchy for information architecture
- Excellent legibility at all sizes

---

## Iconography

### System Icons (SF Symbols)

**AI Modes**:
- Object Detection: `viewfinder.circle.fill`
- Style Transfer: `wand.and.stars`
- Segmentation: `square.3.layers.3d`
- Depth Estimation: `cube.transparent`

**Status Icons**:
- Neural Engine: `brain.head.profile`
- Metal GPU: `square.stack.3d.up.fill`
- Privacy: `lock.shield.fill`
- Performance: `gauge.high`

**Color Treatment**:
- Default: White @ 60% opacity
- Active: Mossfire Primary (full opacity)
- Success: Mossfire Success
- Warning: Mossfire Warning

---

## UI Components

### Buttons

**Primary Button**:
```swift
Background: Mossfire Primary (#E87D3E)
Text: White, 18pt Bold
Padding: 16pt vertical, 24pt horizontal
Corner Radius: 12pt
Shadow: Mossfire Primary @ 30% opacity, 12pt radius
```

**Secondary Button**:
```swift
Background: Transparent with glassmorphic effect
Border: Mossfire Primary @ 50% opacity, 2pt
Text: Mossfire Primary, 18pt Bold
Padding: 16pt vertical, 24pt horizontal
Corner Radius: 12pt
```

### Cards

```swift
Background: Mossfire Dark @ 85% opacity
Corner Radius: 16pt
Shadow: Black @ 20% opacity, 12pt radius, 4pt offset
Border: Optional Mossfire Divider for emphasis
```

### Detection Boxes

```swift
Stroke Width: 3pt
Color: Confidence-based
  - High (80%+): Mossfire Success
  - Medium (60-80%): Mossfire Accent
  - Low (<60%): Mossfire Warning
Shadow: Matching color @ 50% opacity, 8pt radius
Label Background: Mossfire Dark @ 85% opacity
```

---

## Brand Voice

### Tone & Messaging

**Professional Yet Approachable**:
- Use: "NeuroPro helps you see the world differently"
- Avoid: "Our revolutionary AI will change your life"

**Transparent & Honest**:
- Use: "All processing happens on your device"
- Avoid: "Industry-leading privacy" (show, don't tell)

**Technical But Accessible**:
- Use: "60 FPS object detection powered by Metal GPU"
- Avoid: "Optimized neural tensor cores with SIMD instructions"

### Key Messages

1. **Privacy-First**: "Your data never leaves your iPhone"
2. **Performance**: "Faster than your eyes can see (60+ FPS)"
3. **Transparency**: "See exactly how your AI works"
4. **Quality**: "Professional-grade Metal GPU acceleration"
5. **Natural Intelligence**: "Technology that feels organic"

---

## Marketing Materials

### App Store Description

**Headline**:
"Elite AI Vision with Absolute Privacy"

**Subheadline**:
"Metal-accelerated object detection, style transfer, and segmentation - all on your device."

**Key Features** (first 5 bullet points):
- 🔥 60+ FPS real-time object detection
- 🌿 100% on-device processing (zero cloud)
- ⚡ Metal GPU acceleration (3x faster)
- 📊 Live performance metrics (FPS, GPU, latency)
- 🎨 4 AI modes: Detection, Style, Segmentation, Depth

**Mossfire Dusk Aesthetic**:
"Designed with a unique warm, natural color palette that makes cutting-edge technology feel approachable and human."

### Screenshots

**Screenshot 1: Hero**
- Camera view with multiple object detections
- Bounding boxes in Mossfire Success color
- Performance metrics visible at bottom
- Caption: "Real-time object detection at 72 FPS"

**Screenshot 2: Modes**
- Control panel showing all 4 AI modes
- Mossfire Primary accent on selected mode
- Status indicators at bottom
- Caption: "Switch between 4 AI modes instantly"

**Screenshot 3: Performance**
- Full performance dashboard
- GPU utilization graph in Mossfire gradient
- FPS counter in Mossfire Success
- Caption: "Transparent performance metrics"

**Screenshot 4: Privacy**
- Large "100% On-Device" badge
- No cloud icon with slash-through
- Mossfire Secondary color for privacy indicator
- Caption: "Your data never leaves your iPhone"

**Screenshot 5: Style Transfer**
- Before/after comparison
- Artistic filter applied
- Mossfire Accent glow effect
- Caption: "AI-powered style transfer in real-time"

---

## Competitive Positioning

### NeuroPro vs. Competitors

| Attribute | NeuroPro | Halide | Spectre | AI Cam |
|-----------|----------|--------|---------|--------|
| Brand Color | Mossfire Dusk (warm, natural) | Blue (cold, tech) | Purple (mysterious) | Generic |
| Price | $79.99/yr | $99/yr | $2.99 | Free (ads) |
| Performance | 72 FPS | 60 FPS | 30 FPS | 25 FPS |
| Privacy | 100% on-device | 100% on-device | 95% on-device | Cloud-based |
| Transparency | Full metrics | None | None | None |

**NeuroPro Advantage**: Only app combining elite performance, absolute privacy, AND performance transparency with a distinctive warm aesthetic.

---

## Brand Guidelines

### Do's ✅

- Use Mossfire colors consistently across all materials
- Show real performance metrics (actual FPS numbers)
- Emphasize on-device processing
- Demonstrate Metal GPU acceleration visually
- Use natural, organic imagery alongside tech
- Highlight the warm, approachable aesthetic

### Don'ts ❌

- Don't use generic blue/tech colors
- Don't claim "best" or "fastest" without data
- Don't hide technical details
- Don't use stock AI imagery (brains, circuits)
- Don't copy competitor aesthetics
- Don't over-promise features

---

## Social Media

### Hashtags

Primary: `#NeuroPro` `#MossfireDusk`
Secondary: `#MetalGPU` `#OnDeviceAI` `#PrivacyFirst`
Tech: `#iOSDev` `#MetalAPI` `#CoreML` `#SwiftUI`

### Content Pillars

1. **Performance Demos** (40%): FPS comparisons, benchmark videos
2. **Privacy Education** (30%): Explain on-device vs cloud AI
3. **Behind the Scenes** (20%): Metal shaders, optimization techniques
4. **User Testimonials** (10%): Real users, real results

### Visual Style

- Screenshots with Mossfire UI visible
- Videos showing smooth 60 FPS performance
- Before/after comparisons for style transfer
- Performance graphs with Mossfire gradient
- Natural outdoor photography (sunset, forest) + tech overlays

---

## Press Kit

### Boilerplate

"NeuroPro is an elite iOS application that brings professional-grade AI vision capabilities to your iPhone. Powered by Metal GPU acceleration and featuring a distinctive Mossfire Dusk aesthetic, NeuroPro delivers real-time object detection, style transfer, segmentation, and depth estimation - all with 100% on-device processing. With performance transparency built-in, users can see exactly how fast their AI is running. NeuroPro is designed for privacy-conscious users who demand both elite performance and a warm, natural user experience."

### Key Facts

- **Launch Date**: [TBD]
- **Platform**: iOS 16.0+ (iPhone only)
- **Price**: $9.99/month or $79.99/year (7-day free trial)
- **Company**: [Your Company Name]
- **Contact**: [Contact Email]

### Awards & Recognition (Placeholder)

- "Best Design" - [Award Name]
- "Top 10 AI Apps" - [Publication]
- "Featured by Apple" - App Store Editorial

---

## Brand Evolution

### Phase 1: Launch (Current)
- Establish Mossfire Dusk as signature aesthetic
- Focus on performance & privacy messaging
- Build reputation in tech enthusiast community

### Phase 2: Growth (6 months)
- Expand to creative professional market
- Introduce new AI modes
- Develop brand partnerships

### Phase 3: Maturity (12 months)
- Become synonymous with "on-device AI"
- Mossfire Dusk recognized industry-wide
- License technology to other developers

---

## Trademark & Legal

**Trademark**:
NeuroPro™ - [Pending/Registered]
Mossfire Dusk™ - Brand identity (not trademarked)

**Copyright**:
© 2025 [Your Company Name]. All rights reserved.

**Open Source**:
- Mossfire Dusk color palette: Open for community use
- Sample code: MIT License (if published)
- App itself: Proprietary

---

## Contact

**Brand Inquiries**: brand@neuropro.app
**Press**: press@neuropro.app
**Partnerships**: partners@neuropro.app

---

**Document Version**: 1.0
**Last Updated**: [Current Date]
**Status**: Official Brand Guidelines
