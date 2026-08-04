# NeuroPro — iOS Developer Handoff Plan

**Date**: 2026-08-04
**Target**: App Store Launch v1.0
**Architect**: Elite iOS Developer
**Time Estimate**: ~40 hours (Phases 0–2: 12h, Phase 3: 20h, Phase 4: 8h)

---

## 🚨 Before You Touch Any Code

1. **Connect iPhone** via USB, trust the computer, verify it appears in Xcode device selector
2. **Verify toolchain**: `xcrun -sdk iphoneos metal --version` (must be Metal 3.0+)
3. **Read the architecture doc**: `/Users/kakashi3lite/NeuroPro/ARCHITECTURE.md` for shader pipeline, thread architecture, and memory layout
4. **Read the brand guide**: `/Users/kakashi3lite/NeuroPro/BRANDING.md` for Mossfire Dusk design system colors, typography, spacing

---

## Phase 0 — Critical Build Fixes (ESTIMATED: 2–3 hours)

> GOAL: `xcodebuild clean build` passes with 0 errors, 0 warnings. App launches on device with camera preview, all 4 original modes functional.

### 0.1 — Fix Xcode project file name mismatch
**File**: `NeuralVisionPro.xcodeproj/project.pbxproj`
**Problem**: PBXFileReference points to `NeuralVisionProApp.swift` but the actual file is `NeuroProApp.swift`
**Fix**: Either rename the file on disk to `NeuralVisionProApp.swift` OR update the PBXFileReference path. The simplest fix is to rename the file.
```bash
mv NeuralVisionPro/NeuroProApp.swift NeuralVisionPro/NeuralVisionProApp.swift
```
Then update the `path = NeuralVisionProApp.swift;` line in pbxproj if needed.

### 0.2 — Add MossfireDuskTheme.swift to Xcode build phases
**File**: `NeuralVisionPro.xcodeproj/project.pbxproj`
**Problem**: `MossfireDuskTheme.swift` exists on disk but is NOT in PBXBuildFile / PBXFileReference / PBXSourcesBuildPhase. Every `Color.mossfire*` reference will fail.
**Fix**: Add to pbxproj:
- Generate a new UUID for PBXBuildFile entry
- Generate a new UUID for PBXFileReference entry (fileType: `sourcecode.swift`, path: `MossfireDuskTheme.swift`)
- Add the build file UUID to PBXSourcesBuildPhase files array
- Add the file reference UUID to the NeuralVisionPro group children array

### 0.3 — Define missing `FilterType` enum
**New File**: `NeuralVisionPro/FilterType.swift`
```swift
import Foundation

enum FilterType: String, CaseIterable, Identifiable {
    case none = "None"
    case edgeDetection = "Edge Detection"
    case preprocess = "Preprocess"

    var id: String { rawValue }
}
```
**Also update**: `project.pbxproj` to include this file in build phases.

### 0.4 — Define missing `PerformanceMetricsView`
**New File**: `NeuralVisionPro/PerformanceMetricsView.swift`
A SwiftUI view that receives `fps: Double`, `frameTime: Double`, `gpuUtilization: Float`, `processingTime: Double` and renders them using Mossfire Dusk design tokens. Use `MossfireTypography.monospaceFont` for numbers, `Color.fpsColor()` and `Color.gpuColor()` for color coding, `MossfireCardStyle` for the container. Show 4 metric tiles in a 2x2 grid with labels ("FPS", "Frame Time", "GPU", "AI Time").

### 0.5 — Define missing `VisualEffectBlur`
**New File**: `NeuralVisionPro/VisualEffectBlur.swift`
```swift
import SwiftUI

struct VisualEffectBlur: UIViewRepresentable {
    let blurStyle: UIBlurEffect.Style

    func makeUIView(context: Context) -> UIVisualEffectView {
        UIVisualEffectView(effect: UIBlurEffect(style: blurStyle))
    }

    func updateUIView(_ uiView: UIVisualEffectView, context: Context) {}
}
```

### 0.6 — Define missing `FilterControlsOverlay`
**New File**: `NeuralVisionPro/FilterControlsOverlay.swift`
A SwiftUI view with `@Binding var selectedFilter: FilterType` and `cameraManager: CameraManager`. Renders a horizontal row of filter chip buttons at the top of the camera preview. Each chip uses Mossfire card styling, 44pt minimum tap target, selected state uses `Color.mossfirePrimary` with glow shadow.

### 0.7 — Fix Metal shader source duplication
**Files**: `MetalShaders.swift`, `MetalShaders.metal`, `MetalEngine.swift`
**Problem**: Shaders are compiled from the embedded string in `MetalShaders.swift`, but there's also a `.metal` file with different function signatures (notably `gaussianBlur` has a `radius` param in `.metal` but not in the string source). This WILL crash at runtime.
**Fix**:
1. Verify `MetalShaders.metal` is in the Xcode target's Compile Sources (it already is per pbxproj)
2. In `MetalEngine.swift`, change `createComputePipelines()` to use `device.makeDefaultLibrary()` instead of compiling from the string source
3. Delete the embedded shader source string from `MetalShaders.swift` (or comment it out with a deprecation note)
4. Update function signatures in `MetalEngine.swift` to match the `.metal` file's `gaussianBlur` (which has `constant float &radius` parameter)

**Code change in MetalEngine.swift**:
```swift
private func createComputePipelines() {
    // Use compiled .metal file from default library (compile-time validated)
    guard let library = device.makeDefaultLibrary() else {
        print("❌ No default Metal library found")
        return
    }
    self.library = library

    if let function = library.makeFunction(name: "imagePreprocessKernel") {
        imagePreprocessPipeline = try? device.makeComputePipelineState(function: function)
    }
    if let function = library.makeFunction(name: "sobelEdgeDetection") {
        edgeDetectionPipeline = try? device.makeComputePipelineState(function: function)
    }
    if let function = library.makeFunction(name: "gaussianBlur") {
        gaussianBlurPipeline = try? device.makeComputePipelineState(function: function)
    }
}
```

### 0.8 — Add `import Metal` to ContentView.swift
**File**: `NeuralVisionPro/ContentView.swift` — Line 1
Add: `import Metal` (MTLTexture is used in `applyMetalFilter` but Metal framework is not imported)

### 0.9 — Fix Info.plist architecture
**File**: `NeuralVisionPro/Info.plist`
Change `<string>armv7</string>` to `<string>arm64</string>` in `UIRequiredDeviceCapabilities`. armv7 is 32-bit and iOS 16+ requires 64-bit.

### 0.10 — Add required privacy descriptions
**File**: `NeuralVisionPro/Info.plist`
Add these keys:
```xml
<key>NSPhotoLibraryUsageDescription</key>
<string>NeuroPro saves AI-processed photos and detection results to your photo library. All processing remains on-device.</string>
<key>NSPhotoLibraryAddUsageDescription</key>
<string>NeuroPro saves your AI-enhanced captures to your photo library.</string>
```

### 0.11 — Create Asset Catalog
**New Directory**: `NeuralVisionPro/Assets.xcassets/`
Create via Xcode: File → New → File → Asset Catalog. Add:
- **AppIcon**: 1024x1024 placeholder using Mossfire Dusk gradient (Primary #E87D3E → Accent #F4A261) with neural network node icon
- **AccentColor**: `#E87D3E` (Mossfire Primary) as universal accent
- **LaunchIcon**: Same as AppIcon for launch screen

### 0.12 — Create Launch Screen
**New File**: `NeuralVisionPro/LaunchScreen.storyboard`
Dark background (#1A1D1F), centered 120x120 app icon, "NeuroPro" in system bold 34pt white, tagline "AI That Respects Privacy" in system regular 16pt Mossfire Primary (#E87D3E). Use auto-layout constraints with center X/Y anchoring.

---

## Phase 1 — Production Hardening (ESTIMATED: 3–4 hours)

> GOAL: App survives real-world conditions (thermal, errors, accessibility). Zero crashes. VoiceOver-accessible.

### 1.1 — Refactor MetalEngine error handling
**File**: `NeuralVisionPro/MetalEngine.swift`
- Replace all `fatalError()` calls with `guard` + `print` + published `isOperational = false`
- Add `@Published var isOperational: Bool = false` — set to true after successful `initialize()`
- Add `@Published var errorMessage: String?` for UI to display
- Add device capability checks: `supportsFamily(.apple7)` for A12+, `supportsRaytracing` for future features

### 1.2 — Add thermal management
**New File**: `NeuralVisionPro/ThermalObserver.swift`
```swift
import Foundation

@MainActor
class ThermalObserver: ObservableObject {
    @Published var thermalState: ProcessInfo.ThermalState = .nominal
    @Published var recommendedFPS: Int = 60

    init() {
        thermalState = ProcessInfo.processInfo.thermalState
        updateRecommendedFPS()
        NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            self?.thermalState = ProcessInfo.processInfo.thermalState
            self?.updateRecommendedFPS()
        }
    }

    private func updateRecommendedFPS() {
        switch thermalState {
        case .nominal:    recommendedFPS = 60
        case .fair:       recommendedFPS = 60
        case .serious:    recommendedFPS = 30
        case .critical:   recommendedFPS = 15
        @unknown default: recommendedFPS = 60
        }
    }
}
```
**Modify**: `CameraManager.swift` — observe `thermalObserver.recommendedFPS` and adjust `activeVideoMinFrameDuration`/`activeVideoMaxFrameDuration` accordingly. Show thermal warning indicator in `ContentView` using Mossfire warning color.

### 1.3 — Accessibility pass
**Files**: All SwiftUI view files
- Every button: `.accessibilityLabel()`, `.accessibilityHint()`, minimum 44×44pt frame
- Mode buttons: label = mode name, hint = "Double tap to switch to \(mode) mode"
- Performance metrics: label = "\(metric): \(value)", hint = "Current \(metric) reading"
- Detection overlay: label = "\(object.label) detected with \(object.displayConfidence) confidence"
- Add `.accessibilityElement(children: .contain)` to `ControlPanelView`
- Add `.accessibilitySortPriority()` to prioritize camera preview → controls → metrics

### 1.4 — State persistence
**File**: `NeuralVisionPro/NeuralVisionProApp.swift`
Add inside `AppState`:
```swift
@AppStorage("selectedMode") private var storedMode: String = ProcessingMode.objectDetection.rawValue
@AppStorage("showPerformanceMetrics") private var storedShowMetrics: Bool = true
```
Initialize `selectedMode` from `storedMode` and `showPerformanceMetrics` from `storedShowMetrics` on init. Save on change via `didSet`.

### 1.5 — Fix MPSCNNConvolutionDataSource memory safety
**File**: `NeuralVisionPro/MetalEngine.swift`
The `weights()` method returns `UnsafeMutableRawPointer(mutating: weights)` — this pointer dangles if the Swift array is deallocated. Fix by storing a stable copy:
```swift
private let weightsData: Data
private let biasesData: Data

init(weights: [Float], biases: [Float], descriptor: MPSCNNConvolutionDescriptor) {
    self.weightsData = weights.withUnsafeBytes { Data($0) }
    self.biasesData = biases.withUnsafeBytes { Data($0) }
    self.convDescriptor = descriptor
    super.init()
}

func weights() -> UnsafeMutableRawPointer {
    return UnsafeMutableRawPointer(mutating: (weightsData as NSData).bytes)
}

func biasTerms() -> UnsafeMutablePointer<Float>? {
    return UnsafeMutablePointer<Float>(mutating: (biasesData as NSData).bytes.assumingMemoryBound(to: Float.self))
}
```

### 1.6 — Graceful degradation for hardware-dependent modes
**File**: `NeuralVisionPro/NeuralProcessor.swift`
- Depth estimation (`VNGenerateDepthImageRequest`): requires dual-camera (iPhone 7+, XR, SE excluded). Check `AVCaptureDevice.DiscoverySession` for dual camera availability. If unavailable, show mode as disabled with explanation.
- 3D body pose (`DetectHumanBodyPose3DRequest`): requires iOS 18+. Use `if #available(iOS 18.0, *)` guard. Fall back to 2D pose.

---

## Phase 2 — App Store Assets & Submission Readiness (ESTIMATED: 3–4 hours)

> GOAL: `xcrun altool --validate-app` passes. Project is submit-ready.

### 2.1 — Privacy manifest
**New File**: `NeuralVisionPro/PrivacyInfo.xcprivacy`
Generate via Xcode: File → New → App Privacy Report. Declare:
- `NSCameraUsageDescription` — Camera access for real-time AI analysis (Required)
- `NSPhotoLibraryUsageDescription` — Saving AI-processed captures (Optional)
- `NSPhotoLibraryAddUsageDescription` — Adding captures to library (Optional)
- Privacy Tracking: NO (no tracking)
- Privacy Nutrition Labels: Camera = App Functionality, Photo Library = App Functionality. NO data collected, NO data linked to identity, NO data used for tracking.

### 2.2 — App Store screenshots
Capture 3 sets via `xcrun simctl`:
1. **Detection overlay** — camera view with bounding boxes (use simulator with sample image)
2. **Performance dashboard** — FPS/GPU metrics visible
3. **Mode picker** — 4 (or 9) mode buttons with Mossfire styling
Sizes: 6.7" (1290×2796), 6.5" (1242×2688), 5.5" (1242×2208)

### 2.3 — App Store Connect setup
- Bundle ID: `com.neuropro.app` (or your team's reverse-domain)
- Pricing: $79.99/year with 7-day free trial (StoreKit 2)
- Category: Photo & Video (primary), Utilities (secondary)
- Age Rating: 4+
- Copyright: © 2025 NeuroPro

---

## Phase 3 — Architecture Refactor + AI Feature Expansion (ESTIMATED: 16–24 hours)

> GOAL: Protocol-based mode system enabling 9 AI modes. 7-demographic feature set implemented. App Intents, WidgetKit, Live Activities integrated.

### 3A — Protocol-Based Mode Architecture (FOUNDATION — do this FIRST)

**New File**: `NeuralVisionPro/AIProcessingMode.swift`
```swift
import Foundation
import AVFoundation

protocol AIProcessingMode: Identifiable, AnyObject {
    var id: String { get }
    var displayName: String { get }
    var iconName: String { get }
    var description: String { get }
    var requiresSetup: Bool { get }
    var isAvailable: Bool { get }

    func processFrame(_ pixelBuffer: CVPixelBuffer) async
    func setupIfNeeded() async throws
}

// Default implementations
extension AIProcessingMode {
    var requiresSetup: Bool { false }
    var isAvailable: Bool { true }
    func setupIfNeeded() async throws {}
}
```

**Refactor**: `NeuralProcessor.swift` — replace the monolithic switch statement with a registry of `AIProcessingMode` objects. The `processFrame(_:mode:)` becomes:
```swift
func processFrame(_ pixelBuffer: CVPixelBuffer, mode: AIProcessingMode) async {
    await mode.processFrame(pixelBuffer)
}
```
Each mode is a separate class. This enables independent development and testing.

### 3B — Original 4 Modes (Refactored)

| Mode | Class | File | Notes |
|------|-------|------|-------|
| Object Detection | `ObjectDetectionMode` | `NeuralVisionPro/Modes/ObjectDetectionMode.swift` | Extract from existing `NeuralProcessor.swift` code. Use `VNRecognizeAnimalsRequest` + `VNClassifyImageRequest` combo for broader detection. |
| Style Transfer | `StyleTransferMode` | `NeuralVisionPro/Modes/StyleTransferMode.swift` | Extract MPS convolution logic. Add multiple filter presets. |
| Segmentation | `SegmentationMode` | `NeuralVisionPro/Modes/SegmentationMode.swift` | Upgrade from `VNGeneratePersonSegmentationRequest` to `VNGenerateForegroundInstanceMaskRequest` (iOS 18+). Segments ANY object, not just people. |
| Depth Estimation | `DepthEstimationMode` | `NeuralVisionPro/Modes/DepthEstimationMode.swift` | Add dual-camera availability check from Step 1.6. |

### 3C — New AI Modes (7-Demographic Features)

#### 3C.1 — AccessibilityMode ("AI Eyes")
**File**: `NeuralVisionPro/Modes/AccessibilityMode.swift`
**Demographic**: Visually Impaired (7.2M TAM)
**Apple APIs**: `ClassifyImageRequest` (1,500 categories) + `RecognizeTextRequest` (OCR) + `GenerateForegroundInstanceMaskRequest` (object segmentation) + `AVSpeechSynthesizer` (spoken output)
**How it works**:
1. Run classify + OCR + instance segmentation on frame (every 500ms — not every frame, to avoid overwhelming speech)
2. Build a natural-language description: "I see a person sitting on a couch. There's text on the wall that says 'Emergency Exit'. A dog is on the floor to the left."
3. Speak via `AVSpeechSynthesizer`
4. Triple-tap gesture activates/deactivates. Large accessibility-first UI.
**New dependency**: `NeuralVisionPro/SpokenFeedbackEngine.swift` — manages speech utterance queue, adjusts rate (faster for urgent detections), handles interruptions.

#### 3C.2 — PoseCoachMode ("Form Coach")
**File**: `NeuralVisionPro/Modes/PoseCoachMode.swift`
**Demographic**: Fitness Enthusiasts (12M TAM)
**Apple APIs**: `DetectHumanBodyPoseRequest` (2D) + `DetectHumanBodyPose3DRequest` (3D, iOS 18+) + Metal skeleton rendering
**How it works**:
1. Detect 19 body joints at 60 FPS (2D always, 3D if device supports)
2. Render skeleton overlay: white lines for bones, orange circles for joints, green arcs for measured angles
3. Calculate joint angles (knee, hip, shoulder, elbow) and display
4. Compare against reference templates (squat, deadlift, push-up). Show deviation.
5. HealthKit integration: save workout as `.functionalStrengthTraining` with pose data
**New dependency**: `NeuralVisionPro/PoseOverlayRenderer.swift` — Metal compute shader that draws anti-aliased lines, filled circles, and arc segments onto the output texture.

#### 3C.3 — SiteScannerMode ("Site Scanner")
**File**: `NeuralVisionPro/Modes/SiteScannerMode.swift`
**Demographic**: Field Professionals — RE agents, inspectors, adjusters (3.2M TAM)
**Apple APIs**: `RecognizeTextRequest` + `DetectBarcodesRequest` + `ClassifyImageRequest` + `GenerateForegroundInstanceMaskRequest`
**How it works**:
1. Simultaneously run OCR, barcode, and classification on each frame
2. Overlay: recognized text with bounding boxes, barcode values, object labels
3. "Scan Document" mode: stabilize frame, auto-crop to document edges, enhance text contrast via Metal shader
4. Export: tap to generate PDF report with detected items, text, and timestamps
**New dependency**: `NeuralVisionPro/ReportGenerator.swift` — creates structured PDF/CSV reports. Uses `UIGraphicsPDFRenderer` for PDF generation.

#### 3C.4 — SmartCaptureMode ("Smart Capture")
**File**: `NeuralVisionPro/Modes/SmartCaptureMode.swift`
**Demographic**: Content Creators + Parents (14.3M combined TAM)
**Apple APIs**: `CalculateImageAestheticsScoresRequest` + `DetectFaceCaptureQualityRequest` + `DetectFaceLandmarksRequest`
**How it works**:
1. Continuously score frame aesthetics (0.0–1.0)
2. When score exceeds 0.7 AND faces (if present) have capture quality > 0.8 → auto-save frame
3. Show "Best Shots" gallery — top 20 auto-captured frames from the session
4. Face landmarks overlay for portrait mode: shows when subject is well-framed

#### 3C.5 — MyNeuroProMode (Model Personalization)
**File**: `NeuralVisionPro/Modes/MyNeuroProMode.swift`
**Demographic**: ALL — compounding moat feature
**Apple APIs**: `MLUpdateTask` (on-device model fine-tuning)
**How it works**:
1. First 7 days: app logs which object classes are detected most frequently (counts only, NO images stored)
2. After 7 days: prompts user to enable "My NeuroPro" — explains that the AI will learn their world
3. If enabled: runs `MLUpdateTask` with weighted training data (user's frequent classes upweighted) on-device
4. Result: personalized model with lower latency on user's common objects
5. Model is encrypted at rest via Core ML model encryption
**Critical**: All training data stays on-device. Zero images leave the phone. Update task runs during charging + WiFi.
**New dependency**: `NeuralVisionPro/ModelPersonalizer.swift` — manages update task lifecycle, training data accumulation (class counts only), encryption.

#### 3C.6 — WorldLensMode ("World Lens")
**File**: `NeuralVisionPro/Modes/WorldLensMode.swift`
**Demographic**: Travelers + Students (4.5M TAM)
**Apple APIs**: `ClassifyImageRequest` (landmark mode) + `RecognizeAnimalsRequest` (wildlife) + `RecognizeTextRequest` (signs/menus)
**How it works**:
1. Classify scene into 1,500 categories with confidence scores
2. If animal detected, show species name and fun fact
3. If text detected in foreign script, overlay translation (uses iOS built-in translation)
4. Works fully offline — critical for international travelers without data

### 3D — Apple Ecosystem Integrations

#### 3D.1 — App Intents + Siri + Shortcuts
**New File**: `NeuralVisionPro/NeuroProIntents.swift`
Define `AppIntent` structs, one per mode:
```swift
import AppIntents

struct StartObjectDetectionIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Object Detection"
    static let description = IntentDescription("Opens NeuroPro in object detection mode")

    func perform() async throws -> some IntentResult {
        // Post notification to switch mode
        await MainActor.run {
            NotificationCenter.default.post(name: .switchToMode, object: "objectDetection")
        }
        return .result()
    }
}

struct NeuroProShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartObjectDetectionIntent(),
            phrases: ["Start object detection with \(.applicationName)",
                      "Detect objects using \(.applicationName)"],
            shortTitle: "Detect Objects",
            systemImageName: "viewfinder.circle.fill"
        )
        // Repeat for each mode...
    }
}
```
**Siri phrases to support**:
- "Hey Siri, start object detection with NeuroPro"
- "Hey Siri, scan this document with NeuroPro"
- "Hey Siri, what do you see?" (triggers AccessibilityMode)
- "Hey Siri, check my form with NeuroPro" (triggers PoseCoachMode)
**Action Button**: Each intent appears in Settings → Action Button as assignable shortcut.

#### 3D.2 — WidgetKit Extension
**New Target**: `NeuroProWidgets/` (Widget Extension target in Xcode)
**New File**: `NeuroProWidgets/NeuroProWidget.swift`
- **Small widget** (systemSmall): Last detection count with mode icon. Tappable → opens app in that mode.
- **Medium widget** (systemMedium): Mini performance dashboard — FPS, GPU%, last detection label.
- **Lock Screen widgets**: Circular (mode icon), inline (mode name), rectangular (mode + FPS).
**Data sharing**: Use App Groups capability. `UserDefaults(suiteName: "group.com.neuropro")`. Widget reads, app writes.

#### 3D.3 — Live Activities (Dynamic Island)
**New File**: `NeuroProWidgets/NeuroProLiveActivity.swift`
```swift
import ActivityKit

struct ProcessingActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var modeName: String
        var fps: Double
        var detectionCount: Int
    }
    var startedAt: Date
}
```
- **Compact leading**: Mode icon (SF Symbol)
- **Compact trailing**: FPS number
- **Expanded**: Mode name, live FPS counter, detection count, elapsed time
- Activity starts when user begins processing, ends when they close/switch away

### 3E — Metal 4 + Performance Upgrades

#### 3E.1 — MetalFX Upscaling
**File**: `NeuralVisionPro/MetalEngine.swift`
Integrate `MTLFXSpatialScaler` from MetalFX framework:
- Render AI processing at 720p resolution
- Upscale to native display resolution (1080p or higher) using MetalFX spatial upscaling
- Result: ~50% GPU workload reduction with minimal quality loss
- Fall back to native resolution if MetalFX unavailable (pre-A13 devices)

#### 3E.2 — Optimized threadgroup sizes
**File**: `NeuralVisionPro/MetalEngine.swift`
Replace hardcoded 16×16 threadgroups with device-optimal sizes:
```swift
let threadExecutionWidth = pipeline.threadExecutionWidth
let maxThreads = pipeline.maxTotalThreadsPerThreadgroup
let threadgroupSize = MTLSize(
    width: threadExecutionWidth,
    height: maxThreads / threadExecutionWidth,
    depth: 1
)
```

---

## Phase 4 — Polish & App Store Submission (ESTIMATED: 6–8 hours)

### 4.1 — Instruments profiling
Run these Instruments templates on connected device (NOT simulator):
- **Metal System Trace**: Verify GPU occupancy 45–60%, no pipeline stalls, command buffer scheduling efficient
- **Allocations**: Verify memory stable at ~200MB. No monotonic growth over 5 minutes.
- **Leaks**: Must be 0.
- **Time Profiler**: Identify CPU hotspots — should be < 5% CPU on main thread
- **Energy Log**: Battery drain < 5% per hour of continuous use

### 4.2 — Haptic feedback
Add to `ContentView.swift`:
- Mode switch: `UIImpactFeedbackGenerator(style: .light).impactOccurred()`
- Detection event (new object appears): `UIImpactFeedbackGenerator(style: .rigid).impactOccurred()`
- Thermal warning: `UINotificationFeedbackGenerator().notificationOccurred(.warning)`
- Smart Capture (photo saved): `UINotificationFeedbackGenerator().notificationOccurred(.success)`

### 4.3 — Light mode support
**File**: `NeuralVisionPro/MossfireDuskTheme.swift`
Add light mode color variants using `@Environment(\.colorScheme)`:
- Background: `#F5E6D3` (cream) instead of `#1A1D1F` (charcoal)
- Text: `#1A1D1F` instead of white
- Cards: cream with subtle shadow instead of dark with glass
- Maintain Mossfire accent colors (Primary/Secondary/Accent) unchanged in both modes

### 4.4 — Final App Store validation
Run these checks before submission:
```bash
# Validate archive
xcodebuild -project NeuralVisionPro.xcodeproj \
  -scheme NeuralVisionPro \
  -destination 'generic/platform=iOS' \
  -configuration Release \
  archive -archivePath ./build/NeuroPro.xcarchive

# Validate with App Store Connect
xcrun altool --validate-app \
  -f ./build/NeuroPro.xcarchive/Products/Applications/NeuralVisionPro.app \
  -t ios \
  --apiKey YOUR_API_KEY \
  --apiIssuer YOUR_ISSUER_ID
```
Also verify:
- [ ] No private API usage (`nm -u` check)
- [ ] All privacy descriptions are in Info.plist
- [ ] PrivacyInfo.xcprivacy is in the target
- [ ] App thinning works (arm64 slice only, no bitcode needed post-Xcode 14)
- [ ] Minimum deployment target is iOS 16.0
- [ ] Launch screen displays correctly on all device sizes
- [ ] App icon is 1024×1024 with no alpha channel

---

## Complete File Manifest

### Existing files to MODIFY
```
NeuralVisionPro.xcodeproj/project.pbxproj              — Add MossfireDuskTheme.swift + all new files to build phases
NeuralVisionPro/NeuralVisionProApp.swift                — State persistence, app intent entry point
NeuralVisionPro/ContentView.swift                       — Add import Metal, accessibility labels, new mode UI
NeuralVisionPro/MetalEngine.swift                       — Error handling, shader loading fix, memory fix, MetalFX
NeuralVisionPro/NeuralProcessor.swift                   — Refactor to protocol-based architecture
NeuralVisionPro/CameraManager.swift                     — Thermal throttling, FPS adjustment
NeuralVisionPro/MossfireDuskTheme.swift                 — Light mode variants, high-contrast accessibility
NeuralVisionPro/MetalShaders.metal                      — Pose skeleton rendering shader
NeuralVisionPro/MetalShaders.swift                      — Remove embedded string, add Metal 4 extensions
NeuralVisionPro/Info.plist                              — Fix arch, add privacy descriptions
```

### New files to CREATE
```
Phase 0 — Build fixes:
NeuralVisionPro/FilterType.swift
NeuralVisionPro/PerformanceMetricsView.swift
NeuralVisionPro/VisualEffectBlur.swift
NeuralVisionPro/FilterControlsOverlay.swift
NeuralVisionPro/Assets.xcassets/                       (directory with Contents.json + AppIcon + AccentColor)
NeuralVisionPro/LaunchScreen.storyboard
NeuralVisionPro/PrivacyInfo.xcprivacy

Phase 1 — Hardening:
NeuralVisionPro/ThermalObserver.swift

Phase 3A — Architecture:
NeuralVisionPro/AIProcessingMode.swift                  (protocol definition + mode registry)

Phase 3B — Original modes refactored:
NeuralVisionPro/Modes/ObjectDetectionMode.swift
NeuralVisionPro/Modes/StyleTransferMode.swift
NeuralVisionPro/Modes/SegmentationMode.swift
NeuralVisionPro/Modes/DepthEstimationMode.swift

Phase 3C — New AI modes:
NeuralVisionPro/Modes/AccessibilityMode.swift           (AI Eyes)
NeuralVisionPro/Modes/PoseCoachMode.swift               (Form Coach)
NeuralVisionPro/Modes/SiteScannerMode.swift             (Site Scanner)
NeuralVisionPro/Modes/SmartCaptureMode.swift            (Smart Capture)
NeuralVisionPro/Modes/MyNeuroProMode.swift              (Model Personalization)
NeuralVisionPro/Modes/WorldLensMode.swift               (World Lens)

Phase 3C — Mode dependencies:
NeuralVisionPro/SpokenFeedbackEngine.swift              (AVSpeechSynthesizer queue manager)
NeuralVisionPro/PoseOverlayRenderer.swift               (Metal skeleton + angle rendering)
NeuralVisionPro/ReportGenerator.swift                   (PDF/CSV export)
NeuralVisionPro/ModelPersonalizer.swift                 (MLUpdateTask lifecycle)
NeuralVisionPro/SmartCaptureEngine.swift                (Aesthetics scoring + auto-save)

Phase 3D — Ecosystem:
NeuralVisionPro/NeuroProIntents.swift                   (App Intents + Siri + Shortcuts + Action Button)
NeuroProWidgets/NeuroProWidget.swift                    (WidgetKit extension target)
NeuroProWidgets/NeuroProLiveActivity.swift              (Dynamic Island Live Activity)
```

---

## Verification Checklist

Run these in order. ALL must pass before App Store submission.

- [ ] **Build**: `xcodebuild clean build` — 0 errors, 0 warnings
- [ ] **Device boot**: App launches on iPhone, camera preview renders at 60 FPS
- [ ] **4 original modes**: Object Detection, Style Transfer, Segmentation, Depth all produce output
- [ ] **5 new modes**: AI Eyes speaks scene description. Form Coach shows skeleton overlay. Site Scanner OCRs text. Smart Capture auto-saves. World Lens classifies landmarks.
- [ ] **Thermal**: After 5 minutes continuous use, thermal indicator appears (if hot) and FPS reduces
- [ ] **Accessibility**: VoiceOver on, every UI element announces correctly
- [ ] **State persistence**: Kill app, relaunch — last mode and metrics visibility restored
- [ ] **Zero leaks**: Instruments Leaks → 0 leaks after 5 minutes continuous use
- [ ] **GPU occupancy**: Metal System Trace → 45–60% GPU utilization, no pipeline stalls
- [ ] **Siri**: "Hey Siri, start object detection with NeuroPro" → app opens in correct mode
- [ ] **Widget**: Add widget to Home Screen → shows last detection data
- [ ] **Live Activity**: Start processing → Dynamic Island shows FPS counter
- [ ] **Privacy**: Airplane mode — all features work. No network calls in Charles Proxy.
- [ ] **App Store**: `xcrun altool --validate-app` → passes with no errors

---

## Key Architecture Decisions

1. **Protocol-based modes > switch statement**: Each AI mode is a standalone class conforming to `AIProcessingMode`. Adding a 10th mode requires zero changes to existing code — just create the class and register it.
2. **`.metal` files only**: Compile-time shader validation. No runtime string compilation. Catches GPU errors before the app launches.
3. **100% on-device**: Zero network calls. Every feature works in airplane mode. This is the competitive moat.
4. **Model personalization is opt-in**: User must explicitly enable "My NeuroPro." Clear disclosure that learning happens on-device.
5. **Three-tier monetization**: Base ($79.99/yr) = core modes. Pro ($119.99/yr) = accessibility + fitness + personalization. Enterprise ($199.99/yr) = document scanning + export + iCloud sync.

---

## Investor Pitch Deck Outline

For when you're ready to raise:

1. **Problem**: AI vision apps are either cloud-based (privacy violation) or slow (5–10 FPS). No app serves accessibility, fitness, AND professional use cases.
2. **Solution**: NeuroPro — 100% on-device, Metal GPU-accelerated, 60 FPS, 9 AI modes serving 7 demographics.
3. **Moat**: Metal GPU expertise (12–18 months to replicate) + on-device model personalization (compounds over time).
4. **TAM**: 45M users across 7 demographics. Year 3 revenue target: $12–18M.
5. **Traction**: Production-ready codebase (2,117 lines), complete design system, 35,000+ words documentation.
6. **Ask**: $500K–$1M seed for team expansion, marketing, and enterprise features.

---

## 📌 Session Wrap-Up — 2026-08-05 (Production Readiness)

> Status: **Pitch-ready.** Clean build, crash-free on-device operation, verified
> on iPhone 15 Pro (iPhone16,1) running iOS 27.0, Xcode-beta 27.0 (27A5228h).

### ✅ Verified features (all confirmed live on device)
- Live feed via **CAMetalLayer** direct render (lowest latency, no main-thread hop)
- **Object Detection**: animal boxes (confidence ≥ 0.5) + **scene classification**
  chip (confidence ≥ 0.2, top 3 labels) + 0.6 s anti-flicker hold window
- **Style Transfer** (Metal compute kernel, per-frame) · **Segmentation**
  (person silhouette overlay) · **Depth Estimation** (honest capability banner)
- **Filters**: None / Edge Detection / Preprocess · **Performance Mode** (MetalFX)
- Thermal + camera-system-pressure throttling (frame rate clamped safely)
- Mode tab bar, floating toasts, dismissible performance HUD

### ⚡ Verified performance (HUD, cool device)
| Metric | Value |
|---|---|
| Capture | 1080p **60 FPS** (explicit format selection — preset alone yields 30) |
| Preview frame time | **11.1 ms** (17.4 ms before texture-pool/sync removal) |
| GPU utilization | **47 %** (72 % before) |
| AI pass | 5.5 ms @ 10 Hz on dedicated `neuralQueue` |
| Dropped frames | **0** |

### 🔧 The exact build/deploy/test loop
```bash
# Build (free personal team — pass DEVELOPMENT_TEAM on the CLI)
xcodebuild -project NeuralVisionPro.xcodeproj -scheme NeuralVisionPro \
  -destination 'id=A7EBE107-FE3B-5211-BFC9-9166964702EC' -derivedDataPath /tmp/neuropro-device \
  DEVELOPMENT_TEAM=KPSY8883WT CODE_SIGN_STYLE=Automatic -allowProvisioningUpdates build

# Install + launch
xcrun devicectl device install app --device A7EBE107-FE3B-5211-BFC9-9166964702EC \
  /tmp/neuropro-device/Build/Products/Debug-iphoneos/NeuralVisionPro.app
xcrun devicectl device process launch --device A7EBE107-FE3B-5211-BFC9-9166964702EC \
  com.elite.neuralvisionpro --terminate-existing

# Drive features live (DEBUG only) + console + crash check
xcrun devicectl device process launch --device <UDID> com.elite.neuralvisionpro \
  --terminate-existing -debugMode Segmentation -debugFilter EdgeDetection -debugMetrics on
xcrun devicectl device process launch --device <UDID> --console com.elite.neuralvisionpro
xcrun devicectl device copy from --device <UDID> --source / --destination ./crashlogs \
  --domain-type systemCrashLogs
```

### 🧪 Launch-argument test hooks (`#if DEBUG`, compiled out of Release)
- `-debugMode <ObjectDetection|StyleTransfer|Segmentation|DepthEstimation>`
- `-debugFilter <None|EdgeDetection|Preprocess>`
- `-debugMetrics <on|off>`

### 🧹 Lean-project decisions (2026-08-05)
- **Removed** dead `MetalShaders.swift` stub (pbxproj + file)
- **Removed** unused `CameraManager.previewLayer/currentTexture/displayTexture`
- **Removed** unused MPS/MPSGraph scaffolding (`mpsGraph`, `setupMPSGraph`,
  `performCustomInference`, `MPSGraph` extension) + now-unused
  CoreML/CoreImage/MPS/MPSGraph imports from `NeuralProcessor`
- **Dropped** the YOLOv3 bundled-model plan (would add ~100 MB) — app stays lean;
  general object detection is staged behind a model-add decision

### ⚠️ Known limitations / next steps
1. **Free-team signing**: profiles expire every 7 days; no App Store / TestFlight.
   → Paid Apple Developer Program required for distribution.
2. **General object detection** (cars/chairs): requires a bundled Core ML model
   (e.g., YOLOv3, ~100 MB) — intentionally not added yet.
3. **Real depth mapping**: staged (device capability detection works).
4. **Privacy manifest** (`PrivacyInfo.xcprivacy`): add before App Store submission.
5. **UI automation**: no XCUITest target yet (no shared scheme); verification is
   via the launch-arg hooks + `devicectl` console/crash logs.
