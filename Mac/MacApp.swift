import AppIntents
import SwiftUI

@main
struct GlowstripMacApp: App {
  @NSApplicationDelegateAdaptor private var delegate: AppDelegate
  @State private var lights = LightController.shared
  @State private var tab = AppTab.light
  @State private var sheet: StripSheet?
  @AppStorage(MacSettings.showsMenuBar) private var showsMenuBar = true

  init() {
    GlowstripShortcuts.updateAppShortcutParameters()
  }

  var body: some Scene {
    Window("Glowstrip", id: MacWindow.main) {
      MacRootView(tab: $tab, sheet: $sheet)
        .frame(minWidth: 780, minHeight: 560)
        .glowstripStyle(lights)
    }
    .defaultSize(width: 1000, height: 700)
    .windowResizability(.contentMinSize)
    .commands { LightCommands(lights: lights, tab: $tab, sheet: $sheet) }

    Settings {
      SettingsView()
        .glowstripStyle(lights)
    }

    MenuBarExtra("Glowstrip", image: "Icons/TabLight", isInserted: isInMenuBar) {
      MenuBarPanel()
        .glowstripStyle(lights)
    }
    .menuBarExtraStyle(.window)
  }

  /// SwiftUI sets this on every update. Saving it each time would cause the next update, without end.
  private var isInMenuBar: Binding<Bool> {
    Binding(get: { showsMenuBar }, set: { if $0 != showsMenuBar { showsMenuBar = $0 } })
  }
}

enum MacWindow {
  static let main = "main"
}

enum MacSettings {
  static let showsMenuBar = "showsMenuBar"
}

private struct GlowstripStyle: ViewModifier {
  let lights: LightController
  @AppStorage(AppAccent.storageKey) private var accentHex = ""

  func body(content: Content) -> some View {
    let accent = AppAccent.color(forHex: accentHex)
    content
      .environment(lights)
      .environment(\.appAccent, accent)
      .tint(accent)
      .toggleStyle(.switch)
      .formStyle(.grouped)
      // Colors read best against darkness, like a room lit by the strips.
      .preferredColorScheme(.dark)
  }
}

private extension View {
  func glowstripStyle(_ lights: LightController) -> some View { modifier(GlowstripStyle(lights: lights)) }
}

/// The menus, with keyboard shortcuts for what's used most.
private struct LightCommands: Commands {
  let lights: LightController
  @Binding var tab: AppTab
  @Binding var sheet: StripSheet?
  @Environment(\.openWindow) private var openWindow

  var body: some Commands {
    CommandGroup(replacing: .newItem) {
      Button("Add LED Strips…") { show { sheet = .strips } }
        .keyboardShortcut("n")
      Button("Organize Strips…") { show { sheet = .organize } }
        .keyboardShortcut("o", modifiers: [.command, .shift])
        .disabled(lights.devices.isEmpty)
    }
    CommandGroup(before: .sidebar) {
      ForEach(Array(AppTab.allCases.enumerated()), id: \.element) { index, item in
        Button(item.title) { show { tab = item } }
          .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
      }
      Divider()
    }
    CommandMenu("Lights") {
      Button(lights.isOn ? "Turn Off" : "Turn On") { lights.togglePower() }
        .keyboardShortcut("l")
      Divider()
      Button("Brighter") { change(by: 10) }
        .keyboardShortcut(.upArrow)
        .disabled(!lights.isOn)
      Button("Dimmer") { change(by: -10) }
        .keyboardShortcut(.downArrow)
        .disabled(!lights.isOn)
      Divider()
      Button("Stop Effect") { lights.stopEffect() }
        .keyboardShortcut(".")
        .disabled(lights.activeEffect == nil)
      Button(lights.isMicSyncing ? "Stop Listening" : "React to Sound") {
        lights.isMicSyncing ? lights.stopEffect() : lights.startMicSync()
      }
      Divider()
      Button("Refresh Connections") { lights.bluetooth.refresh() }
        .keyboardShortcut("r")
        .disabled(lights.bluetooth.isRefreshing || lights.bluetooth.availability != .poweredOn)
      Button("Disconnect All Strips") { lights.disconnectAll() }
        .disabled(!lights.holdsConnections)
      Button("Connect All Strips") { lights.connectAll() }
        .disabled(!lights.hasDisconnectedStrips)
    }
    CommandGroup(replacing: .help) {
      Link("Glowstrip Help", destination: URL(string: "https://github.com/TheDoctor200/Glowstrip#glowstrip-for-mac")!)
    }
  }

  private func show(_ change: () -> Void) {
    openWindow(id: MacWindow.main)
    change()
  }

  private func change(by percent: Int) {
    let value = Int((lights.brightness * 100).rounded()) + percent
    lights.setBrightness(Double(min(max(value, 5), 100)) / 100)
    lights.persist()
  }
}

extension LightController {
  var holdsConnections: Bool { devices.contains(where: \.autoConnect) }
  var hasDisconnectedStrips: Bool { devices.contains { !$0.autoConnect } }

  /// Lets go of every strip. Most controllers accept one connection at a time, so this frees them for the iPhone.
  func disconnectAll() {
    for device in devices where device.autoConnect { bluetooth.disconnect(device) }
  }

  func connectAll() {
    for device in devices where !device.autoConnect { bluetooth.connect(device) }
    bluetooth.save()
  }
}
