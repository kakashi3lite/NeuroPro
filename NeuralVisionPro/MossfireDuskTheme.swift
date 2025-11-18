//
//  MossfireDuskTheme.swift
//  NeuroPro
//
//  Mossfire Dusk Color System - Premium brand identity
//  Inspired by warm amber sunsets filtering through moss-covered forests
//

import SwiftUI

// MARK: - Mossfire Dusk Color Palette

extension Color {
    // MARK: Primary Colors

    /// Burnt Orange - Primary brand color (fire element)
    static let mossfirePrimary = Color(hex: "E87D3E")

    /// Moss Green - Secondary color (nature element)
    static let mossfireSecondary = Color(hex: "6B8E5A")

    /// Forest Shadow - Tertiary color (depth)
    static let mossfireTertiary = Color(hex: "4A5A3F")

    // MARK: Accent Colors

    /// Warm Amber - Highlights and active states
    static let mossfireAccent = Color(hex: "F4A261")

    /// Charcoal Black - Base background (OLED-optimized)
    static let mossfireDark = Color(hex: "1A1D1F")

    /// Cream - Light text and subtle highlights
    static let mossfireLight = Color(hex: "F5E6D3")

    // MARK: Semantic Colors

    /// Success state (object detected, processing complete)
    static let mossfireSuccess = Color(hex: "6B8E5A")

    /// Warning state (low confidence, thermal throttling)
    static let mossfireWarning = Color(hex: "F4A261")

    /// Error state (failed detection, camera error)
    static let mossfireError = Color(hex: "D94E3E")

    /// Info state (tips, tutorials, hints)
    static let mossfireInfo = Color(hex: "5A8E9E")

    // MARK: UI Element Colors

    /// Card backgrounds with subtle transparency
    static let mossfireCardBackground = Color(hex: "1A1D1F").opacity(0.85)

    /// Glassmorphic overlay for controls
    static let mossfireGlass = Color(hex: "F5E6D3").opacity(0.1)

    /// Divider and border color
    static let mossfireDivider = Color(hex: "6B8E5A").opacity(0.3)

    /// Disabled state
    static let mossfireDisabled = Color.gray.opacity(0.4)

    // MARK: Gradient Definitions

    /// Sunset gradient (fire element)
    static let mossfireSunsetGradient = LinearGradient(
        colors: [Color(hex: "E87D3E"), Color(hex: "F4A261")],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// Forest gradient (nature element)
    static let mossfireForestGradient = LinearGradient(
        colors: [Color(hex: "6B8E5A"), Color(hex: "4A5A3F")],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// Dusk gradient (depth and atmosphere)
    static let mossfireDuskGradient = LinearGradient(
        colors: [Color(hex: "4A5A3F"), Color(hex: "1A1D1F")],
        startPoint: .top,
        endPoint: .bottom
    )

    /// Performance gradient (for GPU/FPS visualization)
    static let mossfirePerformanceGradient = LinearGradient(
        colors: [Color(hex: "6B8E5A"), Color(hex: "F4A261"), Color(hex: "D94E3E")],
        startPoint: .leading,
        endPoint: .trailing
    )

    // MARK: - Helper Initializer

    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

// MARK: - Typography System

struct MossfireTypography {
    // Display (large hero text)
    static let displayFont = Font.system(size: 34, weight: .bold, design: .rounded)

    // Title (section headers)
    static let titleFont = Font.system(size: 24, weight: .semibold, design: .rounded)

    // Headline (important labels)
    static let headlineFont = Font.system(size: 18, weight: .semibold, design: .rounded)

    // Body (regular text)
    static let bodyFont = Font.system(size: 16, weight: .regular, design: .rounded)

    // Caption (small labels, metrics)
    static let captionFont = Font.system(size: 12, weight: .medium, design: .rounded)

    // Monospace (performance numbers, FPS)
    static let monospaceFont = Font.system(size: 16, weight: .semibold, design: .monospaced)
}

// MARK: - Spacing System

struct MossfireSpacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
    static let xl: CGFloat = 32
    static let xxl: CGFloat = 48
}

// MARK: - Shadow System

struct MossfireShadow {
    // Subtle elevation (cards)
    static func soft() -> some View {
        EmptyView()
            .shadow(color: Color.black.opacity(0.1), radius: 8, x: 0, y: 2)
    }

    // Medium elevation (floating buttons)
    static func medium() -> some View {
        EmptyView()
            .shadow(color: Color.black.opacity(0.2), radius: 12, x: 0, y: 4)
    }

    // Strong elevation (modals, alerts)
    static func strong() -> some View {
        EmptyView()
            .shadow(color: Color.black.opacity(0.3), radius: 20, x: 0, y: 8)
    }

    // Glow effect (active elements)
    static func glow(color: Color) -> some View {
        EmptyView()
            .shadow(color: color.opacity(0.5), radius: 16, x: 0, y: 0)
    }
}

// MARK: - Corner Radius System

struct MossfireCornerRadius {
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 24
    static let pill: CGFloat = 999
}

// MARK: - Animation System

struct MossfireAnimation {
    // Quick feedback (button press)
    static let quick = Animation.spring(response: 0.2, dampingFraction: 0.7)

    // Standard transition (mode change)
    static let standard = Animation.spring(response: 0.4, dampingFraction: 0.8)

    // Smooth entrance (view appear)
    static let smooth = Animation.spring(response: 0.6, dampingFraction: 0.85)

    // Elastic bounce (success feedback)
    static let bouncy = Animation.spring(response: 0.5, dampingFraction: 0.6)
}

// MARK: - Theme Configuration

struct MossfireDuskTheme {
    // MARK: Brand Identity

    static let brandName = "NeuroPro"
    static let tagline = "AI That Respects Privacy"
    static let description = "Elite Metal-accelerated AI vision for iOS"

    // MARK: Color Semantics

    struct Colors {
        // Brand
        let primary = Color.mossfirePrimary
        let secondary = Color.mossfireSecondary
        let accent = Color.mossfireAccent

        // Background
        let background = Color.mossfireDark
        let surface = Color.mossfireCardBackground

        // Text
        let textPrimary = Color.white
        let textSecondary = Color.white.opacity(0.7)
        let textTertiary = Color.white.opacity(0.5)

        // Status
        let success = Color.mossfireSuccess
        let warning = Color.mossfireWarning
        let error = Color.mossfireError
        let info = Color.mossfireInfo
    }

    static let colors = Colors()

    // MARK: Component Styles

    struct ButtonStyle {
        static func primary() -> some ViewModifier {
            return PrimaryButtonModifier()
        }

        static func secondary() -> some ViewModifier {
            return SecondaryButtonModifier()
        }
    }

    // MARK: Accessibility

    static let minimumTapTarget: CGFloat = 44
    static let minimumContrastRatio: Double = 7.0 // WCAG AAA
}

// MARK: - Button Modifiers

struct PrimaryButtonModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(MossfireTypography.headlineFont)
            .foregroundColor(.white)
            .padding(.horizontal, MossfireSpacing.lg)
            .padding(.vertical, MossfireSpacing.md)
            .background(Color.mossfirePrimary)
            .cornerRadius(MossfireCornerRadius.md)
            .shadow(color: Color.mossfirePrimary.opacity(0.3), radius: 12, x: 0, y: 4)
    }
}

struct SecondaryButtonModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(MossfireTypography.headlineFont)
            .foregroundColor(Color.mossfirePrimary)
            .padding(.horizontal, MossfireSpacing.lg)
            .padding(.vertical, MossfireSpacing.md)
            .background(Color.mossfireGlass)
            .cornerRadius(MossfireCornerRadius.md)
            .overlay(
                RoundedRectangle(cornerRadius: MossfireCornerRadius.md)
                    .stroke(Color.mossfirePrimary.opacity(0.5), lineWidth: 2)
            )
    }
}

// MARK: - Card Style

struct MossfireCardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Color.mossfireCardBackground)
            .cornerRadius(MossfireCornerRadius.lg)
            .shadow(color: Color.black.opacity(0.2), radius: 12, x: 0, y: 4)
    }
}

extension View {
    func mossfireCard() -> some View {
        modifier(MossfireCardStyle())
    }
}

// MARK: - Performance Color Coding

extension Color {
    /// Returns color based on performance metric (green = good, amber = medium, red = poor)
    static func performanceColor(value: Double, goodThreshold: Double, warningThreshold: Double) -> Color {
        if value >= goodThreshold {
            return .mossfireSuccess
        } else if value >= warningThreshold {
            return .mossfireWarning
        } else {
            return .mossfireError
        }
    }

    /// Returns color for FPS (60+ green, 30-60 amber, <30 red)
    static func fpsColor(_ fps: Double) -> Color {
        performanceColor(value: fps, goodThreshold: 55, warningThreshold: 30)
    }

    /// Returns color for GPU utilization (50-60% green, 60-80% amber, 80%+ red)
    static func gpuColor(_ utilization: Float) -> Color {
        let value = Double(utilization * 100)
        if value <= 60 {
            return .mossfireSuccess
        } else if value <= 80 {
            return .mossfireWarning
        } else {
            return .mossfireError
        }
    }
}
