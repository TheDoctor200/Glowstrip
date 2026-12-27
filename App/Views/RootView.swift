import SwiftUI

enum AppTab: Hashable {
  case light, effects, music, mic
}

/// The app's two tabs, and the strip screens they share.
struct RootView: View {
  @Environment(LightController.self) private var lights
  @Environment(\.scenePhase) private var scenePhase
  @State private var tab = AppTab.light
  @State private var sheet: StripSheet?
  @State private var wasInBackground = false

  var body: some View {
    TabView(selection: $tab) {
      Tab("Light", systemImage: "lightbulb.fill", value: AppTab.light) {
        LightView(onManageStrips: { sheet = .strips }, onShowStrip: { sheet = .strip($0.id) })
      }
      Tab("Effects", systemImage: "sparkles", value: AppTab.effects) {
        EffectsView(onManageStrips: { sheet = .strips }, onShowStrip: { sheet = .strip($0.id) })
      }
      Tab("Music", systemImage: "music.note", value: AppTab.music) {
        MusicView(onManageStrips: { sheet = .strips }, onShowStrip: { sheet = .strip($0.id) })
      }
      Tab("Mic", systemImage: "microphone.fill", value: AppTab.mic) {
        MicView(onManageStrips: { sheet = .strips }, onShowStrip: { sheet = .strip($0.id) })
      }
    }
    .sheet(item: $sheet) { sheet in
      switch sheet {
      case .strips:
        DevicesView()
      case let .strip(id):
        NavigationStack {
          if let device = lights.device(id) {
            DeviceDetailView(device: device)
              .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                  Button("Done") { self.sheet = nil }
                }
              }
          }
        }
      }
    }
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

enum StripSheet: Identifiable {
  case strips
  case strip(UUID)

  var id: String {
    switch self {
    case .strips: "strips"
    case let .strip(id): "strip-\(id.uuidString)"
    }
  }
}

/// Turns every strip that follows the controls on or off.
struct PowerButton: View {
  @Environment(LightController.self) private var lights
  @Environment(\.appAccent) private var accent

  var body: some View {
    Toggle(isOn: Binding(get: { lights.isOn }, set: { lights.setPower($0) })) {
      Label(lights.isOn ? "Turn Off" : "Turn On", systemImage: "power")
    }
    .toggleStyle(.button)
    .tint(lights.isOn ? accent : Color.gray)
    .sensoryFeedback(.impact(weight: .medium), trigger: lights.isOn)
  }
}
