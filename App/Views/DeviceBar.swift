import SwiftUI

/// The strips across the top of the home screen. Selected strips follow the controls.
struct DeviceBar: View {
  @Environment(LightController.self) private var lights
  @Environment(\.appAccent) private var accent
  var onManage: () -> Void
  var inset: CGFloat = 20

  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      GlassEffectContainer(spacing: 8) {
        HStack(spacing: 8) {
          if lights.devices.isEmpty {
            Button(action: onManage) {
              Label("Add LED Strips", systemImage: "plus")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.tint(accent.opacity(0.55)).interactive(), in: .capsule)
          } else {
            RefreshButton()
              .frame(width: 40, height: 40)
              .contentShape(.circle)
              .buttonStyle(.plain)
              .glassEffect(.regular.interactive(), in: .circle)
            ForEach(lights.devices) { device in
              DeviceChip(device: device)
            }
            Button(action: onManage) {
              Image(systemName: "plus")
                .font(.subheadline.weight(.bold))
                .frame(width: 40, height: 40)
                .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel("Add or Manage Strips")
          }
        }
        .padding(.horizontal, inset)
        .padding(.vertical, 6)
      }
    }
    .scrollClipDisabled()
  }
}

/// Checks and restores every Bluetooth connection.
struct RefreshButton: View {
  @Environment(LightController.self) private var lights

  var body: some View {
    let bluetooth = lights.bluetooth
    Button { bluetooth.refresh() } label: {
      TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !bluetooth.isRefreshing)) { context in
        let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1)
        AppIcon("Refresh", size: 20)
          .rotationEffect(.degrees(bluetooth.isRefreshing ? turn * 360 : 0))
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .disabled(bluetooth.isRefreshing || bluetooth.availability != .poweredOn)
    .accessibilityLabel(bluetooth.isRefreshing ? "Refreshing Connections" : "Refresh Connections")
    .sensoryFeedback(.impact(weight: .light), trigger: bluetooth.isRefreshing) { _, new in new }
  }
}

private struct DeviceChip: View {
  let device: LightDevice
  @Environment(LightController.self) private var lights
  @Environment(\.appAccent) private var accent

  var body: some View {
    Toggle(isOn: Binding(get: { device.isIncluded }, set: { lights.setIncluded(device, $0) })) {
      HStack(spacing: 8) {
        StatusDot(device: device)
        Text(device.name)
          .font(.subheadline.weight(.semibold))
          .lineLimit(1)
      }
    }
    .toggleStyle(ChipToggleStyle(tint: accent))
    .accessibilityLabel("\(device.name), \(device.statusText)")
    .accessibilityHint("Turn on to have this strip follow the controls")
    .contextMenu { StripMenu(device: device) }
  }
}

/// What can be done with one strip.
struct StripMenu: View {
  let device: LightDevice
  @Environment(LightController.self) private var lights
  @Environment(\.showStripSheet) private var showSheet

  var body: some View {
    Button("Control Only This Strip", systemImage: "scope") { lights.controlOnly([device]) }
    Button(device.isOn ? "Turn Off" : "Turn On", systemImage: "power") {
      lights.setPower(!device.isOn, for: [device])
    }
    .disabled(!device.isReady)
    Button("Identify", systemImage: "flashlight.on.fill") { lights.identify(device) }
      .disabled(!device.isReady)
    if !lights.groups.isEmpty {
      Picker("Group", systemImage: "folder", selection: Binding(get: { lights.group(of: device)?.id }, set: { lights.setGroup($0, for: device) })) {
        Text("No Group").tag(UUID?.none)
        ForEach(lights.groups) { Text($0.name).tag(Optional($0.id)) }
      }
      .pickerStyle(.menu)
    }
    Divider()
    Button("Schedule", image: .Icons.schedule) { showSheet(.schedule(device.id)) }
    Button("Strip Settings", systemImage: "slider.horizontal.3") { showSheet(.strip(device.id)) }
  }
}

/// Shows a strip's color when it's on, or its connection state.
struct StatusDot: View {
  let device: LightDevice
  @State private var isPulsing = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Group {
      if device.isReady, device.isOn {
        Circle()
          .fill(device.displayColor.vivid.color)
          .shadow(color: device.displayColor.vivid.color.opacity(0.9), radius: 4)
      } else if device.connection == .connecting || device.connection == .searching {
        Circle()
          .strokeBorder(.secondary, lineWidth: 1.5)
          .opacity(isPulsing ? 0.25 : 1)
          .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.8).repeatForever()) { isPulsing = true }
          }
      } else {
        Circle()
          .fill(.gray.opacity(0.45))
      }
    }
    .frame(width: 10, height: 10)
    .accessibilityHidden(true)
  }
}

/// A glass capsule that's tinted when on.
struct ChipToggleStyle: ToggleStyle {
  var tint: Color

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(configuration.isOn ? Color.primary : Color.secondary)
      .padding(.horizontal, 14)
      .padding(.vertical, 10)
      .contentShape(.capsule)
      .glassEffect(
        configuration.isOn ? .regular.tint(tint.opacity(0.45)).interactive() : .regular.interactive(),
        in: .capsule
      )
      .onTapGesture { configuration.isOn.toggle() }
      .sensoryFeedback(.selection, trigger: configuration.isOn)
  }
}
