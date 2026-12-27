import Foundation
import Observation

/// An LED strip controller the person has added.
@MainActor
@Observable
final class LightDevice: Identifiable {
  enum Connection: Equatable {
    case disconnected
    /// Waiting for the controller to come into range.
    case searching
    case connecting
    case connected
  }

  let id: UUID
  var advertisedName: String
  var customName: String?
  var detectedFamily: ControllerFamily?
  var familyOverride: ControllerFamily?
  var colorOrder: ColorOrder
  /// Whether the strip follows the main controls.
  var isIncluded: Bool
  var autoConnect: Bool
  var connection: Connection = .disconnected
  var rssi: Int?
  var isOn = true
  var isUnsupported = false
  /// The color the strip is showing, for the interface.
  var displayColor: RGB

  /// The controller's own dimmer may be below 100% after a built-in effect.
  @ObservationIgnored var needsBrightnessReset = true
  /// Controllers ignore colors while off, and one may have been switched off with its remote.
  @ObservationIgnored var needsPowerOn = true

  init(
    id: UUID, name: String, detectedFamily: ControllerFamily? = nil, colorOrder: ColorOrder = .rgb,
    isIncluded: Bool = true, displayColor: RGB = RGB(1, 0.6, 0.25)
  ) {
    self.id = id
    self.advertisedName = name
    self.detectedFamily = detectedFamily
    self.colorOrder = colorOrder
    self.isIncluded = isIncluded
    self.autoConnect = true
    self.displayColor = displayColor
  }

  var name: String {
    if let customName, !customName.trimmingCharacters(in: .whitespaces).isEmpty { return customName }
    return advertisedName.isEmpty ? "LED Strip" : advertisedName
  }

  var family: ControllerFamily {
    familyOverride ?? detectedFamily ?? .elk
  }

  var isReady: Bool { connection == .connected }

  var statusText: String {
    if isUnsupported { return "Not a supported controller" }
    switch connection {
    case .connected: return isOn ? "Connected" : "Off"
    case .connecting: return "Connecting…"
    case .searching: return "Looking for strip…"
    case .disconnected: return autoConnect ? "Not connected" : "Disconnected"
    }
  }

  // MARK: Persistence

  struct Saved: Codable {
    var id: UUID
    var name: String
    var customName: String?
    var detectedFamily: ControllerFamily?
    var familyOverride: ControllerFamily?
    var colorOrder: ColorOrder
    var isIncluded: Bool
    var autoConnect: Bool
    var displayColor: RGB
    /// Set by earlier versions for virtual strips, which are no longer kept.
    var isDemo: Bool?
  }

  var saved: Saved {
    Saved(
      id: id, name: advertisedName, customName: customName, detectedFamily: detectedFamily,
      familyOverride: familyOverride, colorOrder: colorOrder, isIncluded: isIncluded,
      autoConnect: autoConnect, displayColor: displayColor
    )
  }

  convenience init(saved: Saved) {
    self.init(
      id: saved.id, name: saved.name, detectedFamily: saved.detectedFamily,
      colorOrder: saved.colorOrder, isIncluded: saved.isIncluded, displayColor: saved.displayColor
    )
    customName = saved.customName
    familyOverride = saved.familyOverride
    autoConnect = saved.autoConnect
  }
}

/// A controller seen nearby that hasn't been added yet.
struct NearbyDevice: Identifiable, Equatable {
  let id: UUID
  var name: String
  var rssi: Int
  var family: ControllerFamily?
  var isLikelyLED: Bool

  /// Signal strength from 0 to 1, for signal bars.
  var signal: Double {
    min(max((Double(rssi) + 95) / 50, 0.05), 1)
  }
}
