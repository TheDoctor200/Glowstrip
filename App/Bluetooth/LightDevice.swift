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

  // Hao Deng mesh controllers
  /// A mesh name and password from the person, for controllers set up in the Hao Deng app.
  var meshName: String?
  var meshPassword: String?
  /// The controller's broadcast address, which encrypts its commands.
  var meshAddressBytes: [UInt8]?
  var meshAddress: UInt16 = 0
  /// The controller turned down every mesh login.
  var isLocked = false
  /// Which of `logins` to use next.
  @ObservationIgnored var loginAttempt = 0

  /// The group the person put the strip in.
  var groupID: UUID?

  // Schedule
  var schedules: [ScheduleProfile] = []
  /// Up to when the schedule has been carried out, to catch up on what was missed.
  @ObservationIgnored var scheduleCheckedAt = Date.now
  /// Whether Glowstrip has stored times in the controller, and so has to clear them again.
  @ObservationIgnored var hasStoredTimers = false
  /// What the schedule wants from the strip as soon as it's connected.
  @ObservationIgnored var scheduledPower: Bool?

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
    // Mesh controllers advertise their mesh name, which isn't a friendly name.
    if detectedFamily == .haoDeng { return "Hao Deng Light" }
    return advertisedName.isEmpty ? "LED Strip" : advertisedName
  }

  /// The logins to try on a Hao Deng controller: the person's details if they gave a password, else the
  /// factory password with the advertised mesh name, then with the names controllers are sold with.
  var logins: [(name: String, password: String)] {
    // Earlier versions saved this in place of a missing name.
    let advertised = advertisedName == "LED Controller" ? "" : advertisedName
    let custom = meshName ?? ""
    let name = !custom.isEmpty ? custom : (advertised.isEmpty ? TelinkMesh.defaultName : advertised)
    if let meshPassword, !meshPassword.isEmpty { return [(name, meshPassword)] }
    var logins = [(name, TelinkMesh.defaultPassword)]
    if name == TelinkMesh.genericLogin.name { logins.insert(TelinkMesh.genericLogin, at: 0) }
    if name != TelinkMesh.defaultName { logins.append((TelinkMesh.defaultName, TelinkMesh.defaultPassword)) }
    return logins
  }

  /// Whether the controller was added to the Hao Deng app, which gives it that account's name and password.
  var isPairedWithHaoDeng: Bool {
    family == .haoDeng && advertisedName != "LED Controller" && TelinkMesh.isAccountName(advertisedName)
  }

  var family: ControllerFamily {
    familyOverride ?? detectedFamily ?? .elk
  }

  var isReady: Bool { connection == .connected }

  var statusText: String {
    if isUnsupported { return "Unknown controller" }
    if isLocked { return "Paired with the Hao Deng app" }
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
    var meshName: String?
    var meshPassword: String?
    var meshAddressBytes: [UInt8]?
    var meshAddress: UInt16?
    var schedules: [ScheduleProfile]?
    var scheduleCheckedAt: Date?
    var hasStoredTimers: Bool?
    var groupID: UUID?
  }

  var saved: Saved {
    Saved(
      id: id, name: advertisedName, customName: customName, detectedFamily: detectedFamily,
      familyOverride: familyOverride, colorOrder: colorOrder, isIncluded: isIncluded,
      autoConnect: autoConnect, displayColor: displayColor, meshName: meshName, meshPassword: meshPassword,
      meshAddressBytes: meshAddressBytes, meshAddress: meshAddress, schedules: schedules,
      scheduleCheckedAt: scheduleCheckedAt, hasStoredTimers: hasStoredTimers, groupID: groupID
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
    meshName = saved.meshName
    meshPassword = saved.meshPassword
    meshAddressBytes = saved.meshAddressBytes
    meshAddress = saved.meshAddress ?? 0
    schedules = saved.schedules ?? []
    scheduleCheckedAt = saved.scheduleCheckedAt ?? .now
    hasStoredTimers = saved.hasStoredTimers ?? false
    groupID = saved.groupID
  }
}

/// A controller seen nearby that hasn't been added yet.
struct NearbyDevice: Identifiable, Equatable {
  let id: UUID
  /// The advertised name. For Hao Deng mesh controllers this is the mesh name.
  var name: String
  var rssi: Int
  var family: ControllerFamily?
  var isLikelyLED: Bool
  var mesh: MeshInfo?

  struct MeshInfo: Equatable {
    var addressBytes: [UInt8]
    var meshAddress: UInt16?
  }

  var displayName: String {
    if family == .haoDeng { return "Hao Deng Light" }
    return name.isEmpty ? "LED Controller" : name
  }

  /// Whether the controller was added to the Hao Deng app, so it needs that app's password or a reset.
  var isPairedWithHaoDeng: Bool {
    family == .haoDeng && TelinkMesh.isAccountName(name)
  }

  /// Signal strength from 0 to 1, for signal bars.
  var signal: Double {
    min(max((Double(rssi) + 95) / 50, 0.05), 1)
  }
}
