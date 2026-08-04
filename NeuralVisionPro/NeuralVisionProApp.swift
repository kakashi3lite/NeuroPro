//
//  NeuroProApp.swift
//  NeuroPro
//
//  Elite iOS Metal Application
//  Mossfire Dusk Design System
//  Copyright © 2025. All rights reserved.
//

import Metal
import MetalPerformanceShaders
import SwiftUI

@main
struct NeuroProApp: App {
  @StateObject private var metalEngine = MetalEngine.shared
  @StateObject private var appState = AppState()

  init() {
    // Make stdout unbuffered so device-console capture (devicectl --console)
    // relays print() output in real time instead of losing it on crash.
    setvbuf(stdout, nil, _IONBF, 0)

    // Verify Metal support
    guard MTLCreateSystemDefaultDevice() != nil else {
      fatalError("Metal is not supported on this device")
    }

    // Initialize the Metal engine at launch so CameraManager can safely use
    // it before the root view appears (child onAppear fires before parent).
    // Idempotent — safe even if initialize() is called again later.
    MetalEngine.shared.initialize()

    // Configure Metal for high performance
    configureMetalEnvironment()
  }

  var body: some Scene {
    WindowGroup {
      ContentView()
        .environmentObject(metalEngine)
        .environmentObject(appState)
        .preferredColorScheme(.dark)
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
  // Persisted preferences (survive app relaunch)
  @AppStorage("selectedMode") private var storedMode = ProcessingMode.objectDetection.rawValue
  @AppStorage("showPerformanceMetrics") private var storedShowMetrics = true

  @Published var selectedMode: ProcessingMode = .objectDetection {
    didSet { storedMode = selectedMode.rawValue }
  }
  @Published var isProcessing: Bool = false
  @Published var showPerformanceMetrics: Bool = true {
    didSet { storedShowMetrics = showPerformanceMetrics }
  }

  init() {
    // Override defaults with persisted values (all stored properties already
    // have default values, so reading self here is valid).
    if let mode = ProcessingMode(rawValue: storedMode) {
      selectedMode = mode
    }
    showPerformanceMetrics = storedShowMetrics
  }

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

    /// Short human-readable description shown in the mode-switch toast.
    var hint: String {
      switch self {
      case .objectDetection: return "Detecting animals · scene context on"
      case .styleTransfer: return "Stylizing the live feed"
      case .segmentation: return "Isolating people from the scene"
      case .depthEstimation: return "Depth preview lands in a future build"
      }
    }
  }
}
