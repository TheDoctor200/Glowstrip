import AppIntents
import ServiceManagement
import SwiftUI

/// Glowstrip's settings on the Mac.
struct SettingsView: View {
  @AppStorage(MacSettings.showsMenuBar) private var showsMenuBar = true
  @AppStorage(ShortcutRunner.enabledKey) private var allowsShortcuts = true
  @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
  @State private var errorMessage: String?

  var body: some View {
    Form {
      Section {
        Toggle("Show in Menu Bar", isOn: $showsMenuBar)
        Toggle("Open at Login", isOn: Binding(get: { opensAtLogin }, set: setOpensAtLogin))
      } footer: {
        Text(showsMenuBar
          ? "Glowstrip stays in the menu bar when you close its window, so schedules and effects keep going."
          : "Glowstrip quits when you close its window. Schedules then wait until you open it again.")
          .foregroundStyle(.secondary)
      }
      Section {
        Toggle("Siri & Shortcuts", isOn: $allowsShortcuts)
      } footer: {
        Text("Switch strips, colors, brightness and effects with Siri and the Shortcuts app.")
          .foregroundStyle(.secondary)
      }
      Section {
        AccentPicker()
      }
    }
    .frame(width: 460)
    .fixedSize(horizontal: false, vertical: true)
    .onAppear { opensAtLogin = SMAppService.mainApp.status == .enabled }
    .alert("Couldn’t Change This", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(errorMessage ?? "")
    }
  }

  private func setOpensAtLogin(_ value: Bool) {
    do {
      if value { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    } catch {
      errorMessage = error.localizedDescription
    }
    opensAtLogin = SMAppService.mainApp.status == .enabled
    if value, SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
  }
}
