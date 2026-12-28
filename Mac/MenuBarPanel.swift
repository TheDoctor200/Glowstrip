import SwiftUI

/// Quick controls in the menu bar.
struct MenuBarPanel: View {
  @Environment(LightController.self) private var lights
  @Environment(\.openWindow) private var openWindow
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      header
      if lights.devices.isEmpty {
        Button("Add LED Strips") { open() }
          .buttonStyle(.borderedProminent)
          .controlSize(.large)
          .frame(maxWidth: .infinity)
      } else {
        BrightnessControl()
        SwatchRow()
          .padding(.horizontal, -20)
        if let effect = lights.activeEffect { effectRow(effect) }
        Divider()
        strips
      }
      Divider()
      footer
    }
    .padding(16)
    .frame(width: 330)
  }

  private var header: some View {
    HStack {
      VStack(alignment: .leading, spacing: 1) {
        Text("Glowstrip")
          .font(.headline)
        Text(lights.connectionSummary)
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      Spacer()
      Toggle("All Lights", isOn: Binding(get: { lights.isOn }, set: { lights.setPower($0) }))
        .labelsHidden()
        .disabled(lights.targets.isEmpty)
    }
  }

  private func effectRow(_ effect: Effect) -> some View {
    HStack(spacing: 10) {
      EffectOrb(live: true, effect: effect, size: 22)
      Text(effect.name)
        .lineLimit(1)
      Spacer()
      Button("Stop", systemImage: "stop.fill") { lights.stopEffect() }
        .controlSize(.small)
    }
  }

  /// Grows with the strips up to a point, and scrolls from there.
  private var strips: some View {
    let rows = VStack(spacing: 8) {
      ForEach(lights.devices) { StripRow(device: $0) }
    }
    return ViewThatFits(in: .vertical) {
      rows
      ScrollView { rows }
    }
    .frame(maxHeight: 220)
    .fixedSize(horizontal: false, vertical: lights.devices.count <= 7)
  }

  private var footer: some View {
    HStack(spacing: 8) {
      Button("Open Glowstrip") { open() }
      if lights.holdsConnections {
        Button("Disconnect") { lights.disconnectAll() }
          .help("Lets go of all strips, so your iPhone can connect to them")
      } else if lights.hasDisconnectedStrips {
        Button("Connect") { lights.connectAll() }
          .help("Connects this Mac to all strips again")
      }
      Spacer()
      Button("Quit") { NSApp.terminate(nil) }
    }
    .controlSize(.small)
  }

  private func open() {
    dismiss()
    NSApp.setActivationPolicy(.regular)
    openWindow(id: MacWindow.main)
    NSApp.activate()
  }
}

private struct StripRow: View {
  let device: LightDevice
  @Environment(LightController.self) private var lights

  var body: some View {
    HStack(spacing: 10) {
      StatusDot(device: device)
      VStack(alignment: .leading, spacing: 0) {
        Text(device.name)
          .lineLimit(1)
        if !device.isReady {
          Text(device.statusText)
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }
      Spacer(minLength: 8)
      Toggle("\(device.name) Power", isOn: Binding(get: { device.isReady && device.isOn }, set: { lights.setPower($0, for: [device]) }))
        .labelsHidden()
        .controlSize(.mini)
        .disabled(!device.isReady)
    }
  }
}
