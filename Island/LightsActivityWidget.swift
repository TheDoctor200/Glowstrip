import ActivityKit
import SwiftUI
import WidgetKit

/// The strips in the Dynamic Island and on the Lock Screen.
struct LightsActivityWidget: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: LightsActivityAttributes.self) { context in
      LockScreenView(state: context.state)
        .activityBackgroundTint(.black.opacity(0.75))
        .activitySystemActionForegroundColor(.white)
    } dynamicIsland: { context in
      let state = context.state
      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          Orb(state: state, size: 44)
            .padding(.leading, 4)
            .padding(.top, 7)
        }
        DynamicIslandExpandedRegion(.center) {
          Titles(state: state)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        DynamicIslandExpandedRegion(.trailing) {
          PowerSwitch(state: state)
            .padding(.trailing, 4)
            .padding(.top, 7)
        }
        DynamicIslandExpandedRegion(.bottom) {
          BrightnessRow(state: state)
            .padding(.horizontal, 4)
            .padding(.top, 6)
        }
      } compactLeading: {
        Icon("Lamp", size: 18)
          .foregroundStyle(state.tint)
          .padding(.leading, 2)
      } compactTrailing: {
        Text(state.shortStatus)
          .font(.caption.weight(.semibold))
          .monospacedDigit()
          .foregroundStyle(state.tint)
      } minimal: {
        Icon("Lamp", size: 18)
          .foregroundStyle(state.tint)
      }
      .keylineTint(state.tint)
    }
  }
}

private struct LockScreenView: View {
  let state: LightsActivityAttributes.ContentState

  var body: some View {
    VStack(spacing: 12) {
      HStack(spacing: 12) {
        Orb(state: state, size: 44)
        Titles(state: state)
        Spacer(minLength: 0)
        PowerSwitch(state: state)
      }
      BrightnessRow(state: state)
    }
    .padding(16)
    .foregroundStyle(.white)
  }
}

// MARK: - Pieces

/// A lamp glowing in the strips' colors.
private struct Orb: View {
  let state: LightsActivityAttributes.ContentState
  let size: CGFloat

  var body: some View {
    Circle()
      .fill(state.isOn ? state.gradient : AnyShapeStyle(.white.opacity(0.14)))
      .frame(width: size, height: size)
      .overlay {
        Icon("Lamp", size: size * 0.52)
          .foregroundStyle(state.isOn ? AnyShapeStyle(.black.opacity(0.7)) : AnyShapeStyle(.white.opacity(0.6)))
      }
      .accessibilityHidden(true)
  }
}

private struct Titles: View {
  let state: LightsActivityAttributes.ContentState

  var body: some View {
    VStack(alignment: .leading, spacing: 1) {
      Text(state.headline)
        .font(.headline)
      Text(state.strips)
        .font(.subheadline)
        .foregroundStyle(.white.opacity(0.65))
    }
    .lineLimit(1)
  }
}

private struct PowerSwitch: View {
  let state: LightsActivityAttributes.ContentState

  var body: some View {
    // Without a connection, this tries to switch the strips on once they're back.
    Button(intent: IslandPowerIntent(isOn: !state.isOn)) {
      Icon("Power", size: 20)
        .foregroundStyle(state.isOn ? AnyShapeStyle(.black.opacity(0.75)) : AnyShapeStyle(.white))
        .frame(width: 44, height: 44)
        .background(state.isOn ? AnyShapeStyle(state.tint) : AnyShapeStyle(.white.opacity(0.18)), in: .circle)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(state.isOn ? "Turn Off" : "Turn On")
  }
}

private struct BrightnessRow: View {
  let state: LightsActivityAttributes.ContentState

  var body: some View {
    HStack(spacing: 12) {
      step("Dimmer", by: -10, label: "Dimmer")
      Capsule()
        .fill(.white.opacity(0.16))
        .frame(height: 8)
        .overlay {
          GeometryReader { proxy in
            Capsule()
              .fill(state.gradient)
              .frame(width: max(8, proxy.size.width * Double(state.brightness) / 100))
          }
        }
        .accessibilityElement()
        .accessibilityLabel("Brightness")
        .accessibilityValue("\(state.brightness) percent")
      step("Brighter", by: 10, label: "Brighter")
    }
    .opacity(state.isOn ? 1 : 0.4)
    .disabled(!state.isOn)
  }

  private func step(_ icon: String, by change: Int, label: LocalizedStringKey) -> some View {
    Button(intent: IslandBrightnessIntent(change: change)) {
      Icon(icon, size: 20)
        .frame(width: 44, height: 34)
        .background(.white.opacity(0.14), in: .capsule)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(label)
  }
}

/// One of the Phosphor icons in this extension.
private struct Icon: View {
  let name: String
  let size: CGFloat

  init(_ name: String, size: CGFloat) {
    self.name = name
    self.size = size
  }

  var body: some View {
    Image(name)
      .resizable()
      .scaledToFit()
      .frame(width: size, height: size)
      .accessibilityHidden(true)
  }
}

// MARK: - Appearance

private extension LightsActivityAttributes.ContentState {
  var isOn: Bool { status == .on }

  var headline: String {
    switch status {
    case .on: title
    case .off: "Lights Off"
    case .unreachable: "Not Connected"
    }
  }

  var shortStatus: String {
    switch status {
    case .on: "\(brightness)%"
    case .off: "Off"
    case .unreachable: "–"
    }
  }

  private var palette: [Color] {
    colors.isEmpty ? [.white] : colors.map(Self.color)
  }

  /// The first color, light enough to read on black, or gray while the strips are off.
  var tint: Color { isOn ? palette[0].mix(with: .white, by: 0.25) : .gray }

  var gradient: AnyShapeStyle {
    AnyShapeStyle(LinearGradient(colors: palette, startPoint: .leading, endPoint: .trailing))
  }

  private static func color(_ hex: UInt32) -> Color {
    Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
  }
}

#Preview("Island", as: .dynamicIsland(.expanded), using: LightsActivityAttributes()) {
  LightsActivityWidget()
} contentStates: {
  LightsActivityAttributes.ContentState(status: .on, title: "Warm White", strips: "Desk", colors: [0xFFB46B], brightness: 80)
  LightsActivityAttributes.ContentState(status: .off, title: "Warm White", strips: "Desk", colors: [0xFFB46B], brightness: 80)
}
