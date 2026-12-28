import SwiftUI

/// The app's tabs, and the strip screens they share.
struct RootView: View {
  @Environment(LightController.self) private var lights
  @Environment(\.scenePhase) private var scenePhase
  @State private var tab = AppTab.light
  @State private var sheet: StripSheet?
  @State private var wasInBackground = false

  var body: some View {
    TabView(selection: $tab) {
      Tab("Light", image: "Icons/TabLight", value: AppTab.light) {
        LightView(onManageStrips: { sheet = .strips })
      }
      Tab("Strips", image: "Icons/TabStrips", value: AppTab.strips) {
        StripsView(onManageStrips: { sheet = .strips })
      }
      Tab("Effects", image: "Icons/TabEffects", value: AppTab.effects) {
        EffectsView(onManageStrips: { sheet = .strips })
      }
      Tab("Music", image: "Icons/TabMusic", value: AppTab.music) {
        MusicView(onManageStrips: { sheet = .strips })
      }
      Tab("Mic", image: "Icons/TabMic", value: AppTab.mic) {
        MicView(onManageStrips: { sheet = .strips })
      }
    }
    .stripSheets($sheet)
    .onChange(of: scenePhase) { _, newPhase in
      if newPhase == .background {
        wasInBackground = true
      } else if newPhase == .active, wasInBackground {
        wasInBackground = false
        lights.resumeAfterBackground()
      }
    }
  }
}
