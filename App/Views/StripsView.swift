import SwiftUI

/// The Strips tab: every strip at a glance, sorted into the person's groups.
struct StripsView: View {
  @Environment(LightController.self) private var lights
  @Environment(\.showStripSheet) private var showSheet
  var onManageStrips: () -> Void

  var body: some View {
    NavigationStack {
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 26) {
          ForEach(lights.groups) { group in
            GroupSection(group: group, strips: lights.strips(in: group))
          }
          let ungrouped = lights.strips(in: nil)
          if !ungrouped.isEmpty {
            GroupSection(group: nil, strips: ungrouped)
          }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 16)
      }
      .overlay {
        if lights.devices.isEmpty {
          ContentUnavailableView {
            Label { Text("No Strips Yet") } icon: { AppIcon("TabStrips", size: 52) }
          } description: {
            Text("Add your LED strips to see them all here and sort them into groups.")
          } actions: {
            Button("Add LED Strips", action: onManageStrips)
              .buttonStyle(.borderedProminent)
          }
        }
      }
      .background { AmbientGlow(strength: 0.45) }
      .navigationTitle("Strips")
      .refreshable {
        lights.bluetooth.refresh()
        while lights.bluetooth.isRefreshing, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(200)) }
      }
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          RefreshButton()
        }
        ToolbarItem(placement: .topBarLeading) {
          Button("Add LED Strips", systemImage: "plus", action: onManageStrips)
        }
        ToolbarItem(placement: .topBarTrailing) {
          Button("Organize", image: .Icons.organize) { showSheet(.organize) }
            .disabled(lights.devices.isEmpty)
        }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        ToolbarItem(placement: .topBarTrailing) {
          PowerButton()
        }
      }
    }
  }
}

private struct GroupSection: View {
  let group: StripGroup?
  let strips: [LightDevice]
  @Environment(LightController.self) private var lights
  @Environment(\.showStripSheet) private var showSheet
  @Environment(\.appAccent) private var accent

  private var ready: [LightDevice] { strips.filter(\.isReady) }
  private var isOn: Bool { ready.contains(where: \.isOn) }
  private var title: String { group?.name ?? (lights.groups.isEmpty ? "All Strips" : "No Group") }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 10) {
        VStack(alignment: .leading, spacing: 1) {
          Text(title)
            .font(.title3.weight(.semibold))
            .lineLimit(1)
          Text(strips.isEmpty ? "Empty" : "\(ready.count) of \(strips.count) connected")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        Spacer(minLength: 8)
        if !strips.isEmpty {
          Button("Control Only \(title)", systemImage: "scope") { lights.controlOnly(strips) }
            .labelStyle(.iconOnly)
            .buttonStyle(.glass)
          Toggle(isOn: Binding(get: { isOn }, set: { lights.setPower($0, for: strips) })) {
            Text("\(title) Power")
          }
          .labelsHidden()
          .tint(accent)
          .disabled(ready.isEmpty)
        }
      }
      if strips.isEmpty {
        Button { showSheet(.organize) } label: {
          Text("Move strips here in Organize")
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 22)
            .background(
              RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(.white.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [6, 5]))
            )
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
      } else {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 158), spacing: 12)], spacing: 12) {
          ForEach(strips) { StripTile(device: $0) }
        }
      }
    }
  }
}

/// One strip, with its color, state and power. Tapping it opens its settings.
private struct StripTile: View {
  let device: LightDevice
  @Environment(LightController.self) private var lights
  @Environment(\.showStripSheet) private var showSheet

  var body: some View {
    let isLit = device.isReady && device.isOn
    let color = isLit ? device.displayColor.vivid.color : Color.gray
    let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
    Button { showSheet(.strip(device.id)) } label: {
      VStack(alignment: .leading, spacing: 10) {
        Image(systemName: "light.strip.2.fill")
          .font(.title3)
          .foregroundStyle(isLit ? color : Color.secondary)
          .frame(width: 40, height: 40)
          .background(Circle().fill(color.opacity(0.22)))
        VStack(alignment: .leading, spacing: 2) {
          Text(device.name)
            .font(.body.weight(.semibold))
            .lineLimit(1)
          Text(device.statusText)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(2)
          Label(device.isIncluded ? "Follows controls" : "On its own", systemImage: device.isIncluded ? "checkmark.circle.fill" : "circle")
            .font(.caption2)
            .foregroundStyle(device.isIncluded ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            .lineLimit(1)
            .padding(.top, 2)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(14)
      .background(shape.fill(.white.opacity(0.07)))
      .background(shape.fill(color.opacity(isLit ? 0.14 : 0)))
      .overlay(shape.strokeBorder(.white.opacity(0.1)))
      .contentShape(shape)
    }
    .buttonStyle(.plain)
    .contextMenu { StripMenu(device: device) }
    .overlay(alignment: .topTrailing) {
      Button { lights.setPower(!device.isOn, for: [device]) } label: {
        Image(systemName: "power")
          .font(.body.weight(.semibold))
          .foregroundStyle(isLit ? Color.black : Color.secondary)
          .frame(width: 36, height: 36)
          .background(Circle().fill(isLit ? color : Color.white.opacity(0.1)))
          .padding(12)
          .contentShape(.circle)
      }
      .buttonStyle(.plain)
      .disabled(!device.isReady)
      .opacity(device.isReady ? 1 : 0.4)
      .accessibilityLabel("Turn \(device.name) \(device.isOn ? "Off" : "On")")
      .sensoryFeedback(.impact(weight: .light), trigger: device.isOn)
    }
    .animation(.smooth(duration: 0.25), value: isLit)
  }
}
