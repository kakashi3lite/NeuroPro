//
//  ThermalObserver.swift
//  NeuroPro
//
//  Observes device thermal state and recommends a safe target frame rate.
//  iOS 16+ — uses ProcessInfo.thermalStateDidChangeNotification.
//

import Combine
import Foundation

/// Monitors the device thermal state and derives a safe target FPS.
/// The app should throttle the camera frame rate (and AI processing) when
/// the device is under thermal pressure to avoid forced backgrounding.
/// NOTE: intentionally NOT @MainActor-isolated — it is constructed from
/// `CameraManager.init()` (nonisolated) and all mutations happen on the
/// main queue via `NotificationCenter`'s `queue: .main`.
final class ThermalObserver: ObservableObject {
  @Published private(set) var thermalState: ProcessInfo.ThermalState = .nominal
  @Published private(set) var recommendedFPS: Int = 60

  private var notificationToken: NSObjectProtocol?

  init() {
    thermalState = ProcessInfo.processInfo.thermalState
    updateRecommendedFPS()

    notificationToken = NotificationCenter.default.addObserver(
      forName: ProcessInfo.thermalStateDidChangeNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.thermalState = ProcessInfo.processInfo.thermalState
      self?.updateRecommendedFPS()
    }
  }

  deinit {
    if let token = notificationToken {
      NotificationCenter.default.removeObserver(token)
    }
  }

  /// Maps thermal state to a sustainable frame rate.
  /// - nominal/fair: 60 FPS (full performance)
  /// - serious: 30 FPS (halve load)
  /// - critical: 15 FPS (minimum viable preview)
  private func updateRecommendedFPS() {
    switch thermalState {
    case .nominal:
      recommendedFPS = 60
    case .fair:
      recommendedFPS = 60
    case .serious:
      recommendedFPS = 30
    case .critical:
      recommendedFPS = 15
    @unknown default:
      recommendedFPS = 60
    }
  }
}
