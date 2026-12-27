import SwiftUI

/// A soft glow behind the interface in the color the strips are showing.
struct AmbientGlow: View {
  /// How strongly the glow shows, so screens full of text can tone it down.
  var strength = 1.0
  @Environment(LightController.self) private var lights

  var body: some View {
    Group {
      if lights.isOn, lights.activeEffect != nil {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
          GlowLayer(color: lights.outputColor(at: context.date), intensity: intensity)
        }
      } else {
        GlowLayer(color: lights.isOn ? lights.staticColor : .off, intensity: intensity)
          .animation(.smooth(duration: 0.5), value: lights.staticColor)
          .animation(.smooth(duration: 0.5), value: lights.isOn)
      }
    }
    .ignoresSafeArea()
    .accessibilityHidden(true)
  }

  private var intensity: Double { (0.35 + 0.65 * lights.brightness) * strength }
}

private struct GlowLayer: View {
  let color: RGB
  let intensity: Double

  var body: some View {
    ZStack {
      Color.black
      RadialGradient(
        colors: [color.color.opacity(0.5 * intensity), color.color.opacity(0.16 * intensity), .clear],
        center: UnitPoint(x: 0.5, y: 0.42), startRadius: 0, endRadius: 560
      )
      LinearGradient(colors: [.clear, color.color.opacity(0.12 * intensity)], startPoint: .center, endPoint: .bottom)
    }
  }
}

/// The name of the current color or effect.
struct ColorInfoRow: View {
  @Environment(LightController.self) private var lights

  var body: some View {
    HStack(spacing: 12) {
      if let effect = lights.activeEffect {
        EffectOrb(live: true, effect: effect, size: 36)
        VStack(alignment: .leading, spacing: 2) {
          Text(effect.name)
            .font(.title3.weight(.semibold))
            .lineLimit(1)
          Text(effectStatus(effect))
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        Spacer(minLength: 8)
        Button("Stop", systemImage: "stop.fill") {
          withAnimation(.smooth) { lights.stopEffect() }
        }
        .buttonStyle(.glass)
      } else {
        VStack(alignment: .leading, spacing: 2) {
          Text(lights.isOn ? lights.colorName : "Off")
            .font(.title3.weight(.semibold))
            .contentTransition(.numericText())
          Text(detail)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
        Spacer(minLength: 8)
        if lights.mode == .color {
          let isFavorite = lights.isCurrentColorFavorite
          Button(isFavorite ? "Remove from Favorites" : "Add to Favorites", systemImage: isFavorite ? "heart.fill" : "heart") {
            lights.toggleFavorite()
          }
          .labelStyle(.iconOnly)
          .buttonStyle(.glass)
          .symbolEffect(.bounce, value: isFavorite)
          .sensoryFeedback(.success, trigger: isFavorite) { _, new in new }
        }
      }
    }
    .frame(minHeight: 48)
  }

  private var detail: String {
    if lights.mode == .color { return lights.staticColor.hex }
    return "\(Int((lights.kelvin / 50).rounded()) * 50) K"
  }

  private func effectStatus(_ effect: Effect) -> String {
    if effect.isMusic, lights.soundSource == .music {
      if let song = lights.music.current, lights.music.isPlaying { return "Synced to \(song.title)" }
      return "Music sync is paused"
    }
    if effect.isMusic, lights.isOnlyUsingControllerMics {
      return "Listening with the controller mic"
    }
    if effect.isMusic {
      switch lights.audio.status {
      case .listening: return "Listening to the music"
      case .denied: return "Turn on microphone access in Settings"
      case .unavailable: return "The microphone isn’t available"
      case .idle, .starting: return "Starting the microphone…"
      }
    }
    if effect.isStatic { return "Scene" }
    if effect.isRamp { return effect.id == "relax.sleep" ? "Fades out over 30 minutes" : "Brightens over 15 minutes" }
    return lights.isStreamingEffect ? "Playing from this iPhone" : "Running on your strips"
  }
}

/// Quick colors and saved favorites.
struct SwatchRow: View {
  @Environment(LightController.self) private var lights

  private static let quickColors: [(name: String, color: RGB)] = [
    ("Red", .red), ("Orange", RGB(hue: 0.07, saturation: 1)), ("Yellow", RGB(hue: 0.15, saturation: 1)),
    ("Green", .green), ("Cyan", .cyan), ("Blue", .blue), ("Purple", RGB(hue: 0.78, saturation: 1)),
    ("Pink", RGB(hue: 0.9, saturation: 0.75)), ("White", .white),
  ]

  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 10) {
        ForEach(Self.quickColors, id: \.name) { item in
          swatch(item.color, name: item.name)
        }
        if !lights.favorites.isEmpty {
          Capsule()
            .fill(.white.opacity(0.2))
            .frame(width: 1, height: 26)
            .accessibilityHidden(true)
          ForEach(lights.favorites, id: \.self) { color in
            let hsv = color.hsv
            swatch(color, name: "Favorite, " + ColorNamer.name(hue: hsv.hue, saturation: hsv.saturation))
              .contextMenu {
                Button("Remove Favorite", systemImage: "heart.slash", role: .destructive) {
                  withAnimation(.smooth) { lights.removeFavorite(color) }
                }
              }
          }
        }
      }
      .padding(.horizontal, 20)
      .padding(.vertical, 4)
    }
    .scrollClipDisabled()
  }

  private func swatch(_ color: RGB, name: String) -> some View {
    let isSelected = lights.activeEffect == nil && lights.mode == .color && lights.staticColor.hex == color.hex
    return Button {
      lights.selectColor(color)
      lights.persist()
    } label: {
      Circle()
        .fill(color.color)
        .frame(width: 34, height: 34)
        .overlay {
          Circle().strokeBorder(.white.opacity(isSelected ? 1 : 0.18), lineWidth: isSelected ? 3 : 1)
        }
        .shadow(color: color.color.opacity(isSelected ? 0.7 : 0), radius: 8)
        .padding(2)
        .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(name)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

/// Common white temperatures.
struct WhitePresetRow: View {
  @Environment(LightController.self) private var lights

  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      GlassEffectContainer(spacing: 8) {
        HStack(spacing: 8) {
          ForEach(WhiteScale.presets, id: \.name) { preset in
            presetButton(name: preset.name, kelvin: preset.kelvin)
          }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 4)
      }
    }
    .scrollClipDisabled()
  }

  private func presetButton(name: String, kelvin: Double) -> some View {
    let isSelected = lights.activeEffect == nil && lights.mode == .white && abs(lights.kelvin - kelvin) < 80
    return Button {
      lights.selectWhite(kelvin: kelvin)
      lights.persist()
    } label: {
      HStack(spacing: 7) {
        Circle()
          .fill(RGB.kelvin(kelvin).color)
          .frame(width: 14, height: 14)
        Text(name)
          .font(.subheadline.weight(.medium))
      }
      .padding(.horizontal, 13)
      .padding(.vertical, 9)
      .contentShape(.capsule)
    }
    .buttonStyle(.plain)
    .glassEffect(
      isSelected ? .regular.tint(RGB.kelvin(kelvin).color.opacity(0.45)).interactive() : .regular.interactive(),
      in: .capsule
    )
    .accessibilityLabel("\(name), \(Int(kelvin)) kelvin")
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

/// A large, easy-to-grab brightness bar.
struct BrightnessControl: View {
  @Environment(LightController.self) private var lights

  var body: some View {
    let percent = Int((lights.brightness * 100).rounded())
    let colors = fillColors
    HStack(spacing: 12) {
      Image(systemName: "sun.min.fill")
        .foregroundStyle(.secondary)
      GeometryReader { proxy in
        let width = max(proxy.size.width, 1)
        ZStack(alignment: .leading) {
          Capsule()
            .fill(.white.opacity(0.1))
          Capsule()
            .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
            .frame(width: max(proxy.size.height, width * lights.brightness))
            .shadow(color: (colors.last ?? .white).opacity(0.45), radius: 10)
        }
        .contentShape(Capsule())
        .gesture(
          DragGesture(minimumDistance: 0)
            .onChanged { value in
              lights.setBrightness(Double(value.location.x / width))
            }
            .onEnded { _ in
              lights.persist()
            }
        )
      }
      .frame(height: 44)
      Image(systemName: "sun.max.fill")
        .foregroundStyle(.secondary)
      Text("\(percent)%")
        .font(.subheadline.weight(.semibold))
        .monospacedDigit()
        .frame(minWidth: 46, alignment: .trailing)
    }
    .opacity(lights.isOn ? 1 : 0.5)
    .sensoryFeedback(.impact(weight: .light), trigger: percent == 1 || percent == 100) { _, new in new }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Brightness")
    .accessibilityValue("\(percent) percent")
    .accessibilityAdjustableAction { direction in
      switch direction {
      case .increment: lights.setBrightness(lights.brightness + 0.1)
      case .decrement: lights.setBrightness(lights.brightness - 0.1)
      @unknown default: break
      }
      lights.persist()
    }
  }

  /// The current color, or an effect's palette while one plays.
  private var fillColors: [Color] {
    if let effect = lights.activeEffect {
      let swatches = effect.swatches.map(\.color)
      return swatches.count > 1 ? swatches : [swatches[0].opacity(0.4), swatches[0]]
    }
    let color = lights.staticColor.color
    return [color.opacity(0.4), color]
  }
}
