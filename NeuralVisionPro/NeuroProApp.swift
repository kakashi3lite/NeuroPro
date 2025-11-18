//
//  NeuroProApp.swift
//  NeuroPro
//
//  Elite iOS Metal Application
//  Mossfire Dusk Design System
//  Copyright © 2025. All rights reserved.
//

import SwiftUI
import Metal
import MetalPerformanceShaders

@main
struct NeuroProApp: App {
    @StateObject private var metalEngine = MetalEngine.shared
    @StateObject private var appState = AppState()

    init() {
        // Verify Metal support
        guard MTLCreateSystemDefaultDevice() != nil else {
            fatalError("Metal is not supported on this device")
        }

        // Configure Metal for high performance
        configureMetalEnvironment()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(metalEngine)
                .environmentObject(appState)
                .preferredColorScheme(.dark)
                .onAppear {
                    metalEngine.initialize()
                }
        }
    }

    private func configureMetalEnvironment() {
        // Enable Metal API validation in debug builds
        #if DEBUG
        setenv("METAL_DEVICE_WRAPPER_TYPE", "1", 1)
        setenv("METAL_DEBUG_ERROR_MODE", "0", 1)
        #endif
    }
}

// MARK: - App State Management
class AppState: ObservableObject {
    @Published var selectedMode: ProcessingMode = .objectDetection
    @Published var isProcessing: Bool = false
    @Published var showPerformanceMetrics: Bool = true

    enum ProcessingMode: String, CaseIterable, Identifiable {
        case objectDetection = "Object Detection"
        case styleTransfer = "Style Transfer"
        case segmentation = "Segmentation"
        case depthEstimation = "Depth Estimation"

        var id: String { rawValue }

        var icon: String {
            switch self {
            case .objectDetection: return "viewfinder.circle.fill"
            case .styleTransfer: return "wand.and.stars"
            case .segmentation: return "square.3.layers.3d"
            case .depthEstimation: return "cube.transparent"
            }
        }
    }
}
