# Contributing to NeuroPro

Thank you for your interest in contributing to **NeuroPro**! This document provides guidelines for contributing to this elite iOS Metal application.

## Table of Contents

- [Code of Conduct](#code-of-conduct)
- [Getting Started](#getting-started)
- [Development Setup](#development-setup)
- [Contribution Guidelines](#contribution-guidelines)
- [Pull Request Process](#pull-request-process)
- [Coding Standards](#coding-standards)
- [Testing](#testing)
- [Documentation](#documentation)

---

## Code of Conduct

### Our Pledge

We are committed to providing a welcoming and inclusive environment for all contributors.

### Our Standards

**Positive behavior includes:**
- Using welcoming and inclusive language
- Being respectful of differing viewpoints
- Gracefully accepting constructive criticism
- Focusing on what is best for the community
- Showing empathy towards other contributors

**Unacceptable behavior includes:**
- Harassment, trolling, or insulting comments
- Public or private harassment
- Publishing others' private information
- Other conduct which could reasonably be considered inappropriate

### Enforcement

Violations may result in temporary or permanent ban from the project.

---

## Getting Started

### Before You Begin

1. **Check existing issues**: Search for similar issues or feature requests
2. **Review roadmap**: Check [UX_ENHANCEMENTS.md](UX_ENHANCEMENTS.md) for planned features
3. **Read documentation**: Familiarize yourself with [ARCHITECTURE.md](ARCHITECTURE.md)

### Types of Contributions

We welcome:
- 🐛 **Bug fixes**
- ✨ **New features** (aligned with roadmap)
- 📚 **Documentation improvements**
- 🎨 **UI/UX enhancements**
- ⚡ **Performance optimizations**
- 🧪 **Test coverage**

---

## Development Setup

### Prerequisites

```bash
# Required
- macOS 13.0+ (Ventura or later)
- Xcode 15.0+
- iOS Device with A12+ chip (for testing)
- Git 2.30+

# Recommended
- Xcode Command Line Tools
- SwiftLint (for code quality)
- Instruments (for profiling)
```

### Setup Steps

1. **Fork the repository**
```bash
# Fork on GitHub, then clone your fork
git clone git@github.com:YOUR_USERNAME/NeuroPro.git
cd NeuroPro
```

2. **Add upstream remote**
```bash
git remote add upstream git@github.com:kakashi3lite/NeuroPro.git
git fetch upstream
```

3. **Install dependencies** (optional tools)
```bash
# SwiftLint for code quality
brew install swiftlint

# xcbeautify for readable build output
brew install xcbeautify
```

4. **Open project**
```bash
open NeuralVisionPro.xcodeproj
```

5. **Configure signing**
- Select your development team in Xcode
- Update bundle identifier if needed

---

## Contribution Guidelines

### Creating an Issue

**Bug Reports** should include:
- Clear, descriptive title
- Steps to reproduce
- Expected vs actual behavior
- iOS version, device model
- Screenshots/videos if applicable
- Crash logs (if applicable)

**Feature Requests** should include:
- Clear description of the feature
- Use case and benefits
- Mockups or examples (if UI-related)
- Alignment with Mossfire Dusk design system

### Working on Issues

1. **Comment on issue**: Let others know you're working on it
2. **Create branch**: Use descriptive branch names
3. **Stay focused**: One issue per pull request
4. **Communicate**: Ask questions if stuck

### Branch Naming

```
feature/add-voice-commands
fix/camera-permission-crash
docs/update-build-guide
perf/optimize-metal-shaders
style/mossfire-dark-mode
```

---

## Pull Request Process

### Before Submitting

- [ ] Code follows Swift style guidelines
- [ ] No compiler warnings
- [ ] Mossfire Dusk design system maintained
- [ ] Documentation updated (if needed)
- [ ] Tested on physical device
- [ ] No breaking changes (or clearly documented)
- [ ] Commit messages follow conventions

### PR Template

```markdown
## Description
Brief description of changes

## Type of Change
- [ ] Bug fix
- [ ] New feature
- [ ] Documentation update
- [ ] Performance improvement
- [ ] Code refactoring

## Related Issue
Fixes #123

## Testing
- [ ] Tested on iPhone [model]
- [ ] iOS [version]
- [ ] FPS: [value] (if performance-related)
- [ ] No memory leaks (Instruments)

## Screenshots/Videos
[If UI changes]

## Checklist
- [ ] Code compiles without warnings
- [ ] Follows Mossfire Dusk design system
- [ ] Documentation updated
- [ ] No force unwraps
- [ ] Accessibility considered
```

### Review Process

1. **Automated checks**: CI runs linting and build
2. **Code review**: Maintainer reviews code quality
3. **Design review**: UI changes reviewed for Mossfire Dusk compliance
4. **Performance review**: Metal/GPU changes profiled
5. **Merge**: Squash and merge to main

---

## Coding Standards

### Swift Style Guide

**Follow Apple's Swift API Design Guidelines**

#### Naming Conventions

```swift
// Classes, Structs, Enums: UpperCamelCase
class MetalEngine { }
struct MossfireTheme { }
enum ProcessingMode { }

// Functions, Variables: lowerCamelCase
func processFrame() { }
var gpuUtilization: Float

// Constants: lowerCamelCase
let maximumFPS = 60.0

// Mossfire Colors: mossfirePrefix
static let mossfirePrimary = Color(hex: "E87D3E")
```

#### Code Organization

```swift
// MARK: - Group Related Code
class MyClass {
    // MARK: Properties
    private var property: Type

    // MARK: Initialization
    init() { }

    // MARK: Public Methods
    func publicMethod() { }

    // MARK: Private Methods
    private func privateMethod() { }
}
```

#### Best Practices

```swift
// ✅ Good: Type-safe, no force unwrap
guard let texture = device.makeTexture(descriptor: desc) else {
    return nil
}

// ❌ Bad: Force unwrap
let texture = device.makeTexture(descriptor: desc)!

// ✅ Good: Guard for early return
guard isValid else { return }

// ❌ Bad: Nested if statements
if isValid {
    // deep nesting...
}

// ✅ Good: Descriptive names
let detectionConfidenceThreshold = 0.8

// ❌ Bad: Unclear abbreviations
let dct = 0.8
```

### Metal Shading Language

```metal
// Clear kernel names
kernel void imagePreprocessKernel(...)

// Document complex operations
// Applies 3x3 Sobel operator for edge detection
kernel void sobelEdgeDetection(...)

// Bounds checking
if (gid.x >= texture.get_width() || gid.y >= texture.get_height()) {
    return;
}
```

### Mossfire Dusk Design System

**Always use theme colors:**

```swift
// ✅ Good: Theme colors
Color.mossfirePrimary
Color.mossfireSuccess

// ❌ Bad: Hardcoded colors
Color.orange
Color.green

// ✅ Good: Theme spacing
MossfireSpacing.md

// ❌ Bad: Magic numbers
.padding(16)
```

---

## Testing

### Manual Testing Checklist

- [ ] Build on physical device (not just Simulator)
- [ ] Test all 4 AI modes
- [ ] Verify FPS >60 on supported devices
- [ ] Check memory usage <250MB
- [ ] Test camera permission flow
- [ ] Verify no crashes on rotation
- [ ] Test in low memory conditions
- [ ] Verify thermal throttling handling

### Performance Testing

```swift
// Use Instruments
// Profile GPU usage with Metal System Trace
// Check for memory leaks with Leaks instrument
// Verify FPS with Time Profiler

// Minimum performance targets:
// - Object Detection: 60 FPS @ 1080p
// - GPU Utilization: <60%
// - Memory: <250MB
// - Battery: <6% per hour
```

### Accessibility Testing

- [ ] VoiceOver navigation works
- [ ] Dynamic Type scales properly
- [ ] Contrast ratios meet WCAG AAA (7:1)
- [ ] All interactive elements >44pt
- [ ] Reduce Motion supported

---

## Documentation

### Code Comments

```swift
/// Processes camera frame with selected AI mode
/// - Parameters:
///   - pixelBuffer: Raw camera frame
///   - mode: AI processing mode (Detection, Style, etc.)
/// - Returns: Processing time in seconds
func processFrame(_ pixelBuffer: CVPixelBuffer, mode: ProcessingMode) -> Double {
    // Implementation
}
```

### Markdown Documentation

- Use clear headings
- Include code examples
- Add screenshots for UI features
- Link to related documentation
- Update table of contents

### Updating Documentation

When making changes that affect:
- **Architecture**: Update `ARCHITECTURE.md`
- **Build process**: Update `BUILD_GUIDE.md`
- **Features**: Update `README.md`
- **UX**: Update `UX_ENHANCEMENTS.md`
- **Brand**: Update `BRANDING.md`

---

## Commit Messages

### Format

```
type(scope): subject

body (optional)

footer (optional)
```

### Types

- `feat`: New feature
- `fix`: Bug fix
- `docs`: Documentation only
- `style`: Code style (formatting, no logic change)
- `refactor`: Code refactoring
- `perf`: Performance improvement
- `test`: Adding tests
- `chore`: Maintenance tasks

### Examples

```bash
feat(metal): Add bilateral filter shader

Implements edge-preserving bilateral filter using 5x5 kernel.
Performance: 4.2ms @ 1080p (238 FPS)

Closes #45

---

fix(camera): Handle permission denial gracefully

Previously crashed when user denied camera access.
Now shows alert with settings deeplink.

Fixes #67

---

docs(readme): Update performance benchmarks

Added iPhone 14 Pro benchmarks:
- 72 FPS object detection
- 52% GPU utilization
```

---

## Recognition

Contributors will be:
- Listed in `CONTRIBUTORS.md`
- Credited in release notes
- Acknowledged in app about screen (with permission)

---

## Questions?

- **Technical**: Open a GitHub issue
- **Security**: See [SECURITY.md](SECURITY.md)
- **General**: Contact via GitHub discussions

---

## License

By contributing, you agree that your contributions will be licensed under the MIT License (see [LICENSE](LICENSE)).

Your contributions to documentation will be licensed under CC BY 4.0.

---

**Thank you for contributing to NeuroPro!** 🔥🌿

Together we're building the most elite on-device AI vision app for iOS.
