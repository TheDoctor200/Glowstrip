import SwiftUI

/// The Mic tab: makes the strips react to sound in the room.
struct MicView: View {
  @Environment(LightController.self) private var lights
  @Environment(\.appAccent) private var accent
  var onManageStrips: () -> Void

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: 22) {
          DeviceBar(onManage: onManageStrips, inset: 16)

          Toggle("Listen", isOn: Binding(get: { lights.isMicSyncing }, set: { $0 ? lights.startMicSync() : lights.stopEffect() }))
            .toggleStyle(ListenToggleStyle(accent: accent, level: { lights.audio.frame().level }))
            .padding(.top, 8)

          Text(status)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 32)

          VStack(alignment: .leading, spacing: 14) {
            Toggle(isOn: Binding(get: { lights.usesControllerMic }, set: { lights.setUsesControllerMic($0) })) {
              Text("Use Controller Mic")
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text(controllerMicNote)
              .font(.footnote)
              .foregroundStyle(.secondary)
            Divider()
            Text("Sensitivity")
              .font(.subheadline.weight(.semibold))
            Slider(value: Binding(get: { lights.micSensitivity }, set: { lights.setMicSensitivity($0) })) {
              Text("Sensitivity")
            } minimumValueLabel: {
              AppIcon("SpeakerLow", size: 20)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Less sensitive")
            } maximumValueLabel: {
              AppIcon("Speaker", size: 20)
                .foregroundStyle(.secondary)
                .accessibilityLabel("More sensitive")
            } onEditingChanged: { editing in
              if !editing { lights.persist() }
            }
            .labelsHidden()
          }
          .padding(16)
          .glassEffect(.regular, in: .rect(cornerRadius: 24))
          .padding(.horizontal, 16)

          VStack(alignment: .leading, spacing: 10) {
            Text("Style")
              .font(.headline)
              .padding(.horizontal, 20)
            MusicStylePicker(selection: Binding(get: { lights.micStyle }, set: { lights.setMicStyle($0) }))
            Text("How strips react when they follow the \(Platform.device)’s mic.")
              .font(.footnote)
              .foregroundStyle(.secondary)
              .padding(.horizontal, 20)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.bottom, 24)
      }
      .background { AmbientGlow(strength: 0.6) }
      .navigationTitle("Mic")
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          PowerButton()
        }
      }
    }
  }

  private var status: String {
    guard lights.isMicSyncing else { return "\(Platform.tap) to make your strips react to music and sound around you." }
    if lights.isOnlyUsingControllerMics { return "Your strips are listening with their own mic, even when Glowstrip is closed." }
    switch lights.audio.status {
    case .denied: return "Microphone access is off. Turn it on in \(Platform.microphoneSettingsPath)."
    case .unavailable: return "The \(Platform.device)’s microphone isn’t available right now."
    default: return "Listening through this \(Platform.device)’s mic."
    }
  }

  private var controllerMicNote: String {
    let capable = lights.targets.filter { $0.family.hasBuiltInMicCommands }.map(\.name)
    let support = "ELK-BLEDOM and MELK controllers with a built-in mic listen by themselves. Other strips follow this \(Platform.device)’s mic."
    guard lights.usesControllerMic, !capable.isEmpty else { return support }
    return "\(capable.formatted(.list(type: .and))) can use \(capable.count == 1 ? "its" : "their") own mic. " + support
  }
}

/// A large round button that pulses with the sound while listening.
private struct ListenToggleStyle: ToggleStyle {
  let accent: Color
  var level: () -> Double

  func makeBody(configuration: Configuration) -> some View {
    ListenButtonBody(isOn: configuration.isOn, accent: accent, level: level)
      .contentShape(Circle())
      .onTapGesture { configuration.isOn.toggle() }
      .sensoryFeedback(.impact(weight: .medium), trigger: configuration.isOn)
  }
}

private struct ListenButtonBody: View {
  let isOn: Bool
  let accent: Color
  var level: () -> Double
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isOn || reduceMotion)) { _ in
      let value = isOn && !reduceMotion ? level() : 0
      ZStack {
        Circle()
          .fill(accent.opacity(isOn ? 0.16 : 0.06))
          .scaleEffect(1 + value * 0.35)
        Circle()
          .fill(accent.opacity(isOn ? 0.28 : 0.1))
          .scaleEffect(0.78 + value * 0.22)
        Circle()
          .fill(isOn ? accent : Color.white.opacity(0.1))
          .frame(width: 128, height: 128)
          .shadow(color: accent.opacity(isOn ? 0.6 : 0), radius: 24)
        VStack(spacing: 6) {
          AppIcon(isOn ? "Waveform" : "Microphone", size: 46)
            .id(isOn)
            .transition(.scale(scale: 0.6).combined(with: .opacity))
          Text(isOn ? "Listening" : "Listen")
            .font(.headline)
        }
        .foregroundStyle(.white)
      }
      .frame(width: 210, height: 210)
    }
    .animation(.snappy(duration: 0.25), value: isOn)
  }
}
