import SwiftUI

/// The Effects tab: every lighting effect, grouped by category.
struct EffectsView: View {
  @Environment(LightController.self) private var lights
  var onManageStrips: () -> Void
  var onShowStrip: (LightDevice) -> Void
  @State private var category: EffectCategory?

  private var filtered: [Effect] {
    // Sound-reactive effects live in the Music and Mic tabs.
    Effect.library.filter { $0.category != .music && (category == nil || $0.category == category) }
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 18) {
          DeviceBar(onManage: onManageStrips, onShowDevice: onShowStrip, inset: 16)
          if let effect = lights.activeEffect {
            NowPlayingCard(effect: effect)
              .padding(.horizontal, 16)
              .transition(.move(edge: .top).combined(with: .opacity))
          }
          CategoryBar(selection: $category)
          LazyVGrid(columns: [GridItem(.adaptive(minimum: 158), spacing: 12)], spacing: 12) {
            ForEach(filtered) { effect in
              EffectTile(effect: effect, isActive: lights.activeEffectID == effect.id) {
                withAnimation(.smooth) { lights.startEffect(effect) }
              }
            }
          }
          .padding(.horizontal, 16)
        }
        .padding(.bottom, 16)
        .animation(.smooth, value: category)
        .animation(.smooth, value: lights.activeEffectID)
      }
      .background { AmbientGlow(strength: 0.45) }
      .navigationTitle("Effects")
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          PowerButton()
        }
      }
    }
  }
}

/// Filters the library by category.
private struct CategoryBar: View {
  @Binding var selection: EffectCategory?
  @Environment(\.appAccent) private var accent

  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      GlassEffectContainer(spacing: 8) {
        HStack(spacing: 8) {
          chip(title: "All", symbol: "square.grid.2x2.fill", value: nil)
          ForEach(EffectCategory.allCases.filter { $0 != .music }) { category in
            chip(title: category.title, symbol: category.symbol, value: category)
          }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
      }
    }
    .scrollClipDisabled()
  }

  private func chip(title: String, symbol: String, value: EffectCategory?) -> some View {
    let isSelected = selection == value
    return Button {
      selection = value
    } label: {
      Label(title, systemImage: symbol)
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(isSelected ? Color.primary : Color.secondary)
        .padding(.horizontal, 13)
        .padding(.vertical, 9)
        .contentShape(.capsule)
    }
    .buttonStyle(.plain)
    .glassEffect(isSelected ? .regular.tint(accent.opacity(0.5)).interactive() : .regular.interactive(), in: .capsule)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .sensoryFeedback(.selection, trigger: isSelected) { _, new in new }
  }
}

/// One effect in the grid, with a live preview of its colors.
private struct EffectTile: View {
  let effect: Effect
  let isActive: Bool
  var action: () -> Void

  var body: some View {
    Button(action: action) {
      VStack(alignment: .leading, spacing: 0) {
        HStack(alignment: .top) {
          EffectOrb(effect: effect, size: 34)
          Spacer()
          Image(systemName: isActive ? "waveform" : effect.symbol)
            .font(.body.weight(.semibold))
            .foregroundStyle(isActive ? Color.primary : Color.secondary)
            .symbolEffect(.variableColor.iterative, isActive: isActive)
            .contentTransition(.symbolEffect(.replace))
        }
        Spacer(minLength: 10)
        Text(effect.name)
          .font(.headline)
          .lineLimit(1)
          .minimumScaleFactor(0.8)
        HStack(spacing: 5) {
          if effect.classic != nil {
            Image(systemName: "cpu")
          } else if effect.isMusic {
            Image(systemName: "microphone.fill")
          }
          Text(caption)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .padding(.top, 2)
        PaletteBar(colors: effect.swatches)
          .padding(.top, 10)
      }
      .padding(14)
      .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
      .background {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
          .fill(.white.opacity(isActive ? 0.12 : 0.06))
      }
      .overlay {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
          .strokeBorder(
            isActive ? AnyShapeStyle(LinearGradient(colors: effect.swatches.map(\.color), startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Color.white.opacity(0.08)),
            lineWidth: isActive ? 2 : 1
          )
      }
      .contentShape(.rect(cornerRadius: 22))
    }
    .buttonStyle(TileButtonStyle())
    .accessibilityLabel(effect.name)
    .accessibilityValue(isActive ? "Playing" : "")
    .accessibilityHint(caption)
    .accessibilityAddTraits(isActive ? .isSelected : [])
  }

  private var caption: String {
    if effect.classic != nil { return "Built-in" }
    if effect.isMusic { return "Reacts to music" }
    return effect.category.title
  }
}

private struct TileButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? 0.96 : 1)
      .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
  }
}

/// A thin bar of an effect's colors.
private struct PaletteBar: View {
  let colors: [RGB]

  var body: some View {
    Capsule()
      .fill(LinearGradient(colors: colors.count > 1 ? colors.map(\.color) : [colors[0].color, colors[0].color], startPoint: .leading, endPoint: .trailing))
      .frame(height: 5)
      .opacity(0.9)
  }
}

/// A glowing circle that plays an effect's colors.
struct EffectOrb: View {
  var live = false
  let effect: Effect
  var size: CGFloat = 32

  @Environment(LightController.self) private var lights
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    TimelineView(.animation(minimumInterval: 1.0 / 24, paused: reduceMotion)) { context in
      let color = (live ? lights.outputColor(at: context.date) : effect.previewColor(at: context.date))
      let shown = reduceMotion ? (effect.swatches.first ?? .white) : color
      Circle()
        .fill(
          RadialGradient(
            colors: [shown.mixed(with: .white, 0.35).color, shown.color, shown.scaled(0.6).color],
            center: UnitPoint(x: 0.4, y: 0.35), startRadius: 0, endRadius: size * 0.6
          )
        )
        .overlay { Circle().strokeBorder(.white.opacity(0.18), lineWidth: 1) }
        .background {
          Circle()
            .fill(shown.color.opacity(0.55))
            .blur(radius: size * 0.3)
        }
        .frame(width: size, height: size)
    }
    .accessibilityHidden(true)
  }
}

/// Controls for the effect that's playing.
private struct NowPlayingCard: View {
  let effect: Effect
  @Environment(LightController.self) private var lights

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(spacing: 14) {
        EffectOrb(live: true, effect: effect, size: 48)
        VStack(alignment: .leading, spacing: 2) {
          Text("Now Playing")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
          Text(effect.name)
            .font(.title3.weight(.bold))
            .lineLimit(1)
        }
        Spacer(minLength: 8)
        Button("Stop", systemImage: "stop.fill") {
          withAnimation(.smooth) { lights.stopEffect() }
        }
        .buttonStyle(.glass)
      }

      if effect.usesSpeed, !effect.isStatic, !effect.isMusic {
        Slider(value: Binding(get: { lights.effectSpeed }, set: { lights.setEffectSpeed($0) })) {
          Text("Speed")
        } minimumValueLabel: {
          Image(systemName: "tortoise.fill")
            .foregroundStyle(.secondary)
            .accessibilityLabel("Slower")
        } maximumValueLabel: {
          Image(systemName: "hare.fill")
            .foregroundStyle(.secondary)
            .accessibilityLabel("Faster")
        } onEditingChanged: { editing in
          if !editing { lights.persist() }
        }
      }

      Label(note, systemImage: noteSymbol)
        .font(.footnote)
        .foregroundStyle(.secondary)
    }
    .padding(16)
    .glassEffect(.regular, in: .rect(cornerRadius: 26))
  }

  private var note: String {
    if effect.isMusic, lights.soundSource == .music {
      return "Following the songs playing in Glowstrip’s Music tab."
    }
    if effect.isMusic, lights.isOnlyUsingControllerMics {
      return "Your strips are listening with their own mic."
    }
    if effect.isMusic {
      switch lights.audio.status {
      case .denied: return "Microphone access is off. Turn it on in Settings › Privacy › Microphone."
      case .unavailable: return "The microphone isn’t available right now."
      default: return "Listening through the microphone. Play music nearby or on this iPhone."
      }
    }
    if effect.isStatic { return "A steady scene on every strip that follows the controls." }
    if lights.isStreamingEffect { return "Playing in sync from this iPhone. Keep Glowstrip open." }
    return "Running on the controllers, so it keeps going after you close Glowstrip."
  }

  private var noteSymbol: String {
    if effect.isMusic { return "microphone.fill" }
    if effect.isStatic { return "lightbulb.fill" }
    return lights.isStreamingEffect ? "iphone" : "cpu"
  }
}
