import SwiftUI

@main
struct GlowstripApp: App {
  @State private var lights = LightController()
  @AppStorage(AppAccent.storageKey) private var accentHex = ""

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
