import SwiftUI

@main
struct GlowstripApp: App {
  @State private var lights = LightController()

  var body: some Scene {
    WindowGroup {
      RootView()
        .environment(lights)
        // Colors read best against darkness, like a room lit by the strips.
        .preferredColorScheme(.dark)
    }
  }
}
