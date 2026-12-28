import SwiftUI

/// The main window: a sidebar with the same sections as the iPhone app's tabs.
struct MacRootView: View {
  @Binding var tab: AppTab
  @Binding var sheet: StripSheet?

  var body: some View {
    NavigationSplitView {
      List(AppTab.allCases, id: \.self, selection: Binding(get: { tab }, set: { if let new = $0 { tab = new } })) { item in
        Label { Text(item.title) } icon: { AppIcon(item.icon, size: 18) }
      }
      .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 260)
      .safeAreaInset(edge: .bottom) { ConnectionSummary(onManage: showStrips) }
    } detail: {
      switch tab {
      case .light: LightView(onManageStrips: showStrips)
      case .strips: StripsView(onManageStrips: showStrips)
      case .effects: EffectsView(onManageStrips: showStrips)
      case .music: MusicView(onManageStrips: showStrips)
      case .mic: MicView(onManageStrips: showStrips)
      }
    }
    .stripSheets($sheet)
  }

  private func showStrips() { sheet = .strips }
}

extension AppTab: CaseIterable {
  static var allCases: [AppTab] { [.light, .strips, .effects, .music, .mic] }

  var title: String {
    switch self {
    case .light: "Light"
    case .strips: "Strips"
    case .effects: "Effects"
    case .music: "Music"
    case .mic: "Mic"
    }
  }

  var icon: String { "Tab" + title }
}

/// How many strips are connected, or what's in the way.
private struct ConnectionSummary: View {
  var onManage: () -> Void
  @Environment(LightController.self) private var lights

  var body: some View {
    Button(action: onManage) {
      HStack(spacing: 8) {
        Circle()
          .fill(isConnected ? Color.green : Color.gray.opacity(0.6))
          .frame(width: 8, height: 8)
        Text(lights.connectionSummary)
          .font(.caption)
          .foregroundStyle(.secondary)
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .help("Add or manage strips")
  }

  private var isConnected: Bool { lights.devices.contains(where: \.isReady) }
}

extension LightController {
  var connectionSummary: String {
    switch bluetooth.availability {
    case .poweredOff: return "Bluetooth is off"
    case .unauthorized: return "Bluetooth isn’t allowed"
    case .unsupported: return "No Bluetooth"
    default: break
    }
    guard !devices.isEmpty else { return "No strips yet" }
    return "\(devices.filter(\.isReady).count) of \(devices.count) connected"
  }
}
