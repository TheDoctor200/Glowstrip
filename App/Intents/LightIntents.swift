import AppIntents
import UIKit

// These run in the app, which iOS opens in the background if needed. As Live Activity intents they may
// also add the Dynamic Island from there.

struct SwitchLightsIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "Turn Lights On or Off"
  static let description = IntentDescription("Turns your LED strips on or off: the ones that follow the main controls, or a strip or group you choose.")
  static var parameterSummary: some ParameterSummary {
    Summary("Turn \(\.$state) \(\.$strips)")
  }

  @Parameter(title: "State", default: .on) var state: LightSwitch
  @Parameter(title: "Strips", description: "Leave this empty for all strips that follow the main controls.") var strips: StripsEntity?

  @MainActor func perform() async throws -> some IntentResult {
    try await ShortcutRunner.switchLights(state == .on, strips: strips)
    return .result()
  }
}

struct ToggleLightsIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "Toggle Lights"
  static let description = IntentDescription("Turns your LED strips off if they’re on, and on if they’re off.")
  static var parameterSummary: some ParameterSummary {
    Summary("Toggle \(\.$strips)")
  }

  @Parameter(title: "Strips", description: "Leave this empty for all strips that follow the main controls.") var strips: StripsEntity?

  @MainActor func perform() async throws -> some IntentResult {
    let lights = LightController.shared
    let isOn = strips.map { $0.strips(in: lights).contains(where: \.isOn) } ?? lights.isOn
    try await ShortcutRunner.switchLights(!isOn, strips: strips)
    return .result()
  }
}

struct SetColorIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "Set Light Color"
  static let description = IntentDescription("Shows a color or a white on the strips that follow the main controls.")
  static var parameterSummary: some ParameterSummary {
    Summary("Set the lights to \(\.$color)")
  }

  @Parameter(title: "Color") var color: LightColor

  @MainActor func perform() async throws -> some IntentResult {
    try await ShortcutRunner.run { lights in
      switch color.value {
      case let .kelvin(kelvin): lights.selectWhite(kelvin: kelvin)
      case let .color(color): lights.selectColor(color)
      }
    }
    return .result()
  }
}

struct SetBrightnessIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "Set Light Brightness"
  static let description = IntentDescription("Changes the brightness of the strips that follow the main controls, and turns them on.")
  static var parameterSummary: some ParameterSummary {
    Summary("Set the lights to \(\.$brightness) percent")
  }

  @Parameter(title: "Brightness", default: 50, inclusiveRange: (1, 100)) var brightness: Int

  @MainActor func perform() async throws -> some IntentResult {
    try await ShortcutRunner.run { lights in
      lights.setBrightness(Double(brightness) / 100)
      if !lights.isOn { lights.setPower(true) }
    }
    return .result()
  }
}

struct StartEffectIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "Start Light Effect"
  static let description = IntentDescription("Starts an effect on the strips that follow the main controls. Glowstrip opens if the effect is played from your iPhone instead of by the controller.")
  static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
  static var parameterSummary: some ParameterSummary {
    Summary("Start \(\.$effect)")
  }

  @Parameter(title: "Effect") var effect: EffectEntity

  @MainActor func perform() async throws -> some IntentResult {
    guard let chosen = Effect.byID[effect.id] else { throw ShortcutError.unknownEffect }
    try await ShortcutRunner.run { $0.startEffect(chosen) }
    if LightController.shared.isStreamingEffect, UIApplication.shared.applicationState == .background {
      // iOS would pause the effect after a few seconds in the background.
      try await continueInForeground(alwaysConfirm: false)
    }
    return .result()
  }
}

struct StopEffectIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "Stop Light Effect"
  static let description = IntentDescription("Stops the effect and returns to the last color.")

  @MainActor func perform() async throws -> some IntentResult {
    try await ShortcutRunner.run { lights in
      if lights.activeEffect != nil {
        lights.stopEffect()
      } else {
        // The app was closed in between, but the controller may still be playing an effect by itself.
        lights.selectAgain()
      }
    }
    return .result()
  }
}

struct LightsAreOnIntent: AppIntent {
  static let title: LocalizedStringResource = "Check If Lights Are On"
  static let description = IntentDescription("Tells you whether the strips are on, for example to use with If.")
  static var parameterSummary: some ParameterSummary {
    Summary("Check if \(\.$strips) are on")
  }

  @Parameter(title: "Strips", description: "Leave this empty for all strips that follow the main controls.") var strips: StripsEntity?

  @MainActor func perform() async throws -> some IntentResult & ReturnsValue<Bool> {
    try ShortcutRunner.checkIsEnabled()
    let lights = LightController.shared
    return .result(value: strips.map { $0.strips(in: lights).contains(where: \.isOn) } ?? lights.isOn)
  }
}

struct GlowstripShortcuts: AppShortcutsProvider {
  static let shortcutTileColor = ShortcutTileColor.purple

  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: SwitchLightsIntent(),
      phrases: ["Turn \(\.$state) \(.applicationName)", "Turn \(.applicationName) \(\.$state)", "Switch \(\.$state) \(.applicationName)"],
      shortTitle: "On or Off", systemImageName: "power")
    AppShortcut(
      intent: ToggleLightsIntent(),
      phrases: ["Toggle \(.applicationName)", "Switch \(.applicationName)"],
      shortTitle: "Toggle", systemImageName: "lightswitch.on")
    AppShortcut(
      intent: SetColorIntent(),
      phrases: ["Set \(.applicationName) to \(\.$color)", "Make \(.applicationName) \(\.$color)", "Change the \(.applicationName) color"],
      shortTitle: "Color", systemImageName: "paintpalette.fill")
    AppShortcut(
      intent: SetBrightnessIntent(),
      phrases: ["Set the \(.applicationName) brightness", "Dim \(.applicationName)"],
      shortTitle: "Brightness", systemImageName: "sun.max.fill")
    AppShortcut(
      intent: StartEffectIntent(),
      phrases: ["Start \(\.$effect) in \(.applicationName)", "Start a \(.applicationName) effect"],
      shortTitle: "Effect", systemImageName: "sparkles")
    AppShortcut(
      intent: StopEffectIntent(),
      phrases: ["Stop the \(.applicationName) effect"],
      shortTitle: "Stop Effect", systemImageName: "stop.fill")
  }
}
