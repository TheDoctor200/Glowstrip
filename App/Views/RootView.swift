import SwiftUI

enum AppTab: Hashable {
  case light, strips, effects, music, mic
}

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
    .environment(\.showStripSheet, ShowStripSheet(sheet: $sheet))
    .sheet(item: $sheet) { sheet in
      switch sheet {
      case .strips:
        DevicesView()
      case .organize:
        OrganizeView()
      case let .schedule(id):
        if let device = lights.device(id) { SchedulesView(only: device) }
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
  case schedule(UUID)
  case organize

  var id: String {
    switch self {
    case .strips: "strips"
    case let .strip(id): "strip-\(id.uuidString)"
    case let .schedule(id): "schedule-\(id.uuidString)"
    case .organize: "organize"
    }
  }
}

/// Opens one of the screens for strips, above whichever tab is showing.
struct ShowStripSheet {
  var sheet: Binding<StripSheet?>

  func callAsFunction(_ newSheet: StripSheet) { sheet.wrappedValue = newSheet }
}

extension EnvironmentValues {
  @Entry var showStripSheet = ShowStripSheet(sheet: .constant(nil))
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
