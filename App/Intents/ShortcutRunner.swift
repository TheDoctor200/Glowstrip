import AppIntents
import Foundation

enum ShortcutError: Error, CustomLocalizedStringResourceConvertible {
  case turnedOff, noStrips, disconnected, bluetoothOff, noPermission, unreachable, unknownEffect
  /// Some strips have the change, but not these.
  case missing([String])

  var localizedStringResource: LocalizedStringResource {
    switch self {
    case .turnedOff: "Shortcuts are turned off in Glowstrip’s settings."
    case .noStrips: "There are no strips to control. Add one in Glowstrip, or let one follow the main controls."
    case .disconnected: "The strip is disconnected in Glowstrip. Connect it there first."
    case .bluetoothOff: "Bluetooth is off."
    case .noPermission: "Glowstrip isn’t allowed to use Bluetooth."
    case .unreachable: "The strip can’t be reached. Check that it has power and that no other app is connected to it."
    case .unknownEffect: "This effect isn’t in Glowstrip anymore."
    case let .missing(names): "Glowstrip couldn’t reach \(names.formatted(.list(type: .and))). The other strips have changed."
    }
  }
}

/// Carries out shortcuts, which may start with the app closed and no strip connected yet.
/// They only report what went wrong: a message on success would have to be closed every time.
@MainActor
enum ShortcutRunner {
  static let enabledKey = "shortcuts.isEnabled"

  static func checkIsEnabled() throws {
    guard UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true else { throw ShortcutError.turnedOff }
  }

  /// Changes the main controls and waits until the strips that follow them have it.
  static func run(_ change: (LightController) -> Void) async throws {
    try checkIsEnabled()
    let lights = LightController.shared
    let strips = lights.targets
    try check(strips)
    change(lights)
    lights.persist()
    try await deliver(to: strips)
  }

  static func switchLights(_ on: Bool, strips entity: StripsEntity?) async throws {
    guard let entity else { return try await run { $0.setPower(on) } }
    try checkIsEnabled()
    let lights = LightController.shared
    let strips = entity.strips(in: lights)
    try check(strips)
    lights.switchStrips(on, strips)
    try await deliver(to: strips)
  }

  private static func check(_ strips: [LightDevice]) throws {
    guard !strips.isEmpty else { throw ShortcutError.noStrips }
    guard strips.contains(where: \.autoConnect) else { throw ShortcutError.disconnected }
  }

  private static func deliver(to strips: [LightDevice]) async throws {
    let lights = LightController.shared
    let reached = await lights.deliver(to: strips)
    #if os(iOS)
    await lights.island.refresh(fromShortcut: true)
    #endif
    if reached.isEmpty {
      switch lights.bluetooth.availability {
      case .poweredOff, .unsupported: throw ShortcutError.bluetoothOff
      case .unauthorized: throw ShortcutError.noPermission
      default: throw ShortcutError.unreachable
      }
    }
    let missing = strips.filter { !$0.isReady }.map(\.name)
    guard missing.isEmpty else { throw ShortcutError.missing(missing) }
  }
}
