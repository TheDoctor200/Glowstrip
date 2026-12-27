import AppIntents
import SwiftUI

@main
struct GlowstripApp: App {
  @State private var lights = LightController.shared
  @AppStorage(AppAccent.storageKey) private var accentHex = ""

  init() {
    // Shortcuts and the Dynamic Island can start the app without showing it.
    LightController.shared.island.start()
    GlowstripShortcuts.updateAppShortcutParameters()
  }

  var body: some Scene {
    WindowGroup {
      let accent = AppAccent.color(forHex: accentHex)
      RootView()
        .environment(lights)
        .environment(\.appAccent, accent)
        .tint(accent)
        // Colors read best against darkness, like a room lit by the strips.
        .preferredColorScheme(.dark)
    }
  }
}
