import SwiftUI

enum AppTab: Hashable {
  case light, strips, effects, music, mic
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

extension View {
  /// Shows the screens for strips above this view.
  func stripSheets(_ sheet: Binding<StripSheet?>) -> some View {
    modifier(StripSheets(sheet: sheet))
  }

  /// Sheets fill the iPhone's screen, but take the size of what's in them on the Mac.
  func sheetSize(width: CGFloat = 520, height: CGFloat = 600) -> some View {
    #if os(iOS)
    self
    #else
    frame(width: width, height: height)
      // Sheets don't take these over from the window.
      .toggleStyle(.switch)
      .formStyle(.grouped)
    #endif
  }
}

private struct StripSheets: ViewModifier {
  var sheet: Binding<StripSheet?>
  @Environment(LightController.self) private var lights

  func body(content: Content) -> some View {
    content
      .environment(\.showStripSheet, ShowStripSheet(sheet: sheet))
      .sheet(item: sheet) { shown in
        Group {
          switch shown {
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
                      Button("Done") { sheet.wrappedValue = nil }
                    }
                  }
              }
            }
          }
        }
        .sheetSize()
      }
  }
}
