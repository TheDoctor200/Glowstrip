import ActivityKit
import AppIntents

/// What the Dynamic Island and the Lock Screen show about the strips.
struct LightsActivityAttributes: ActivityAttributes {
  struct ContentState: Codable, Hashable {
    enum Status: String, Codable {
      case on, off, unreachable
    }

    var status: Status
    /// The color or effect that's showing.
    var title: String
    /// Which strips it's showing on.
    var strips: String
    /// One color, or an effect's palette, as 0xRRGGBB.
    var colors: [UInt32]
    /// From 1 to 100.
    var brightness: Int
  }
}

/// What the buttons in the Dynamic Island do.
enum IslandCommand: Sendable {
  case power(Bool)
  /// Changes the brightness by some percentage points.
  case brightness(by: Int)

  /// Carries out a command. The buttons always run in the app, which sets this when it starts.
  @MainActor static var perform: ((IslandCommand) async -> Void)?
}

struct IslandPowerIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "Switch Lights"
  static let isDiscoverable = false

  @Parameter(title: "On") var isOn: Bool

  init() {}
  init(isOn: Bool) { self.isOn = isOn }

  func perform() async throws -> some IntentResult {
    await IslandCommand.perform?(.power(isOn))
    return .result()
  }
}

struct IslandBrightnessIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "Change Brightness"
  static let isDiscoverable = false

  @Parameter(title: "Change") var change: Int

  init() {}
  init(change: Int) { self.change = change }

  func perform() async throws -> some IntentResult {
    await IslandCommand.perform?(.brightness(by: change))
    return .result()
  }
}
