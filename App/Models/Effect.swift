import Foundation

enum EffectCategory: String, CaseIterable, Identifiable, Sendable {
  case classic, ambient, nature, party, holiday, scenes, relax, music

  var id: String { rawValue }

  var title: String {
    switch self {
    case .classic: "Built-in"
    case .ambient: "Ambient"
    case .nature: "Nature"
    case .party: "Party"
    case .holiday: "Holidays"
    case .scenes: "Scenes"
    case .relax: "Relax"
    case .music: "Music"
    }
  }

  var symbol: String {
    switch self {
    case .classic: "cpu"
    case .ambient: "sparkles"
    case .nature: "leaf.fill"
    case .party: "party.popper.fill"
    case .holiday: "gift.fill"
    case .scenes: "sofa.fill"
    case .relax: "figure.mind.and.body"
    case .music: "music.note"
    }
  }
}

/// How lights react to sound, used by the Music and Mic tabs.
enum MusicStyle: String, CaseIterable, Identifiable, Sendable {
  case pulse, spectrum, disco, strobe, mellow

  var id: String { rawValue }

  var title: String {
    switch self {
    case .pulse: "Pulse"
    case .spectrum: "Spectrum"
    case .disco: "Party"
    case .strobe: "Strobe"
    case .mellow: "Mellow"
    }
  }

  /// The name of the style's `AppIcon`.
  var icon: String {
    switch self {
    case .pulse: "Pulse"
    case .spectrum: "Equalizer"
    case .disco: "DiscoBall"
    case .strobe: "Lightning"
    case .mellow: "Waves"
    }
  }

  /// The effect that plays this style.
  var effect: Effect? {
    Effect.library.first { effect in
      if case let .music(style) = effect.motion { return style == self }
      return false
    }
  }
}

/// How an effect's color changes over time. A 4-pin strip shows one color at a time,
/// so every effect is a color that varies with time.
enum Motion: Sendable {
  case solid
  case fade(hold: Double, transition: Double)
  case jump(step: Double)
  case strobe(rate: Double, duty: Double)
  case breathe(period: Double, minimum: Double)
  case flicker(rate: Double, depth: Double)
  case rainbow(period: Double)
  case heartbeat(period: Double)
  case lightning(frequency: Double)
  /// A decay of 0 gives slow, gentle twinkles instead of sharp sparkles.
  case sparkle(rate: Double, density: Double, decay: Double)
  case wave(period: Double)
  case drift(period: Double)
  case police(period: Double)
  case siren(period: Double)
  case ramp(duration: Double)
  case random(step: Double, smooth: Bool)
  case pulse(period: Double, decay: Double)
  case fireworks
  case tv
  case disco(rate: Double)
  case breathing478
  case music(MusicStyle)
}

/// A snapshot of the music the microphone hears.
struct AudioFrame: Sendable {
  var level: Double
  var sinceBeat: Double
  var beats: Int

  /// A steady 120 BPM groove, used to preview music effects.
  static func simulated(at t: Double) -> AudioFrame {
    let beatLength = 0.5
    let beats = Int((t / beatLength).rounded(.down))
    let since = t - Double(beats) * beatLength
    let level = 0.3 + 0.5 * exp(-since * 6) + 0.2 * FX.noise(t * 3, seed: 4)
    return AudioFrame(level: min(level, 1), sinceBeat: since, beats: beats)
  }
}

struct Effect: Identifiable, Hashable, Sendable {
  let id: String
  let name: String
  let symbol: String
  let category: EffectCategory
  let palette: [RGB]
  let motion: Motion
  var classic: ClassicEffect?
  var usesSpeed = true

  init(
    _ id: String, _ name: String, _ symbol: String, _ category: EffectCategory,
    _ palette: [RGB], _ motion: Motion, classic: ClassicEffect? = nil, usesSpeed: Bool = true
  ) {
    self.id = id
    self.name = name
    self.symbol = symbol
    self.category = category
    self.palette = palette
    self.motion = motion
    self.classic = classic
    self.usesSpeed = usesSpeed
  }

  static func == (lhs: Effect, rhs: Effect) -> Bool { lhs.id == rhs.id }
  func hash(into hasher: inout Hasher) { hasher.combine(id) }

  var isMusic: Bool {
    if case .music = motion { return true }
    return false
  }

  /// A scene that holds one color and doesn't need to be streamed.
  var isStatic: Bool {
    if case .solid = motion { return true }
    return false
  }

  var isRamp: Bool {
    if case .ramp = motion { return true }
    return false
  }

  /// Colors that represent the effect in the interface.
  var swatches: [RGB] {
    let colors = palette.filter { max($0.r, $0.g, $0.b) > 0.12 }
    if colors.isEmpty {
      return [.red, .yellow, .green, .cyan, .blue, .magenta]
    }
    return colors.map(\.vivid)
  }

  /// The effect's color at real time `date`, for previews in the interface.
  func previewColor(at date: Date) -> RGB {
    let now = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 86_400)
    if case let .ramp(duration) = motion {
      return color(at: FX.fract(now / 10) * duration)
    }
    return color(at: now)
  }

  /// The effect's color `t` seconds after it started.
  func color(at t: Double, audio: AudioFrame? = nil) -> RGB {
    let p = palette.isEmpty ? [RGB.red] : palette
    let n = p.count
    func at(_ index: Int) -> RGB { p[((index % n) + n) % n] }

    switch motion {
    case .solid:
      return p[0]

    case let .fade(hold, transition):
      let step = hold + transition
      let index = Int((t / step).rounded(.down))
      let local = t - Double(index) * step
      if local < hold { return at(index) }
      return at(index).mixed(with: at(index + 1), FX.smooth((local - hold) / transition))

    case let .jump(step):
      return at(Int((t / step).rounded(.down)))

    case let .strobe(rate, duty):
      let x = t * rate
      return FX.fract(x) < duty ? at(Int(x.rounded(.down))) : .off

    case let .breathe(period, minimum):
      let x = t / period
      let level = minimum + (1 - minimum) * (0.5 - 0.5 * cos(2 * .pi * FX.fract(x)))
      return at(Int(x.rounded(.down))).scaled(level)

    case let .flicker(rate, depth):
      let flame = FX.fbm(t * rate, seed: 11)
      let tone = FX.stretch(FX.fbm(t * rate * 0.21, seed: 29))
      return FX.sample(p, at: tone).scaled(1 - depth + depth * FX.stretch(flame))

    case let .rainbow(period):
      return RGB(hue: t / period, saturation: 1)

    case let .heartbeat(period):
      let x = t / period
      let phase = FX.fract(x)
      let beat = max(
        FX.bump(phase, center: 0.08, width: 0.08),
        0.65 * FX.bump(phase, center: 0.27, width: 0.08)
      )
      return at(Int(x.rounded(.down))).scaled(0.08 + 0.92 * beat)

    case let .lightning(frequency):
      let base = p[0].scaled(0.75 + 0.25 * FX.noise(t * 0.6, seed: 5))
      let bolt = n > 1 ? p[1] : .white
      let slots = t * 3
      let slot = Int(slots.rounded(.down))
      guard FX.hash(slot &* 7 &+ 13) < frequency else { return base }
      let local = FX.fract(slots)
      var flash = FX.bump(local, center: 0.12, width: 0.07)
      if FX.hash(slot &* 3 &+ 1) < 0.6 {
        flash = max(flash, 0.75 * FX.bump(local, center: 0.34, width: 0.06))
      }
      if FX.hash(slot &+ 777) < 0.3 {
        flash = max(flash, 0.9 * FX.bump(local, center: 0.56, width: 0.1))
      }
      return base.mixed(with: bolt, flash)

    case let .sparkle(rate, density, decay):
      let base = p[0].scaled(0.7 + 0.3 * FX.noise(t * 0.5, seed: 3))
      let x = t * rate
      let slot = Int(x.rounded(.down))
      guard FX.hash(slot &* 17 &+ 5) < density else { return base }
      let pick = n > 1 ? 1 + Int(FX.hash(slot &* 31 &+ 9) * Double(n - 1)) : 0
      let local = FX.fract(x)
      let envelope: Double
      if decay > 0 {
        envelope = exp(-local / rate * decay) * FX.smooth(local * 12) * FX.smooth((1 - local) * 6)
      } else {
        envelope = pow(sin(.pi * local), 2)
      }
      return base.mixed(with: at(pick), envelope)

    case let .wave(period):
      let x = 0.5 + 0.32 * sin(2 * .pi * t / period) + 0.18 * sin(2 * .pi * t / (period * 2.7) + 1.3)
      let level = 0.82 + 0.18 * sin(2 * .pi * t / (period * 0.63) + 0.4)
      return FX.sample(p, at: x).scaled(level)

    case let .drift(period):
      let x = FX.stretch(FX.fbm(t / period, seed: 41, octaves: 2))
      let level = 0.72 + 0.28 * FX.fbm(t / (period * 0.6), seed: 77, octaves: 2)
      return FX.sample(p, at: x).scaled(level)

    case let .police(period):
      let phase = FX.fract(t / period)
      let first = p[0]
      let second = n > 1 ? p[1] : RGB.blue
      switch phase {
      case 0..<0.07, 0.12..<0.19: return first
      case 0.5..<0.57, 0.62..<0.69: return second
      default: return .off
      }

    case let .siren(period):
      let level = pow(sin(.pi * FX.fract(t / period)), 2)
      return p[0].scaled(0.06 + 0.94 * level)

    case let .ramp(duration):
      return FX.sample(p, at: t / duration)

    case let .random(step, smooth):
      let index = Int((t / step).rounded(.down))
      func pick(_ k: Int) -> RGB {
        let roll = FX.hash(k &* 13 &+ 7)
        return palette.isEmpty ? RGB(hue: roll, saturation: 1) : at(Int(roll * Double(n)))
      }
      guard smooth else { return pick(index) }
      return pick(index).mixed(with: pick(index + 1), FX.smooth(FX.fract(t / step)))

    case let .pulse(period, decay):
      let x = t / period
      let since = FX.fract(x) * period
      return at(Int(x.rounded(.down))).scaled(0.05 + 0.95 * exp(-since * decay))

    case .fireworks:
      let length = 1.4
      let shellIndex = Int((t / length).rounded(.down))
      let local = t - Double(shellIndex) * length
      if FX.hash(shellIndex &* 5 &+ 2) < 0.18 { return .off }
      let shell = at(Int(FX.hash(shellIndex &* 11 &+ 3) * Double(n)))
      if local < 0.35 {
        return RGB(1, 0.75, 0.4).scaled(0.04 + 0.14 * local / 0.35)
      }
      let crackle = 0.75 + 0.25 * FX.noise(t * 28, seed: shellIndex)
      return shell.scaled(exp(-(local - 0.35) * 2.6) * crackle)

    case .tv:
      let scene = Int((t / 2.3).rounded(.down)) &* 7 &+ Int((t / 3.7).rounded(.down)) &* 13
      let base = at(Int(FX.hash(scene) * Double(n))).mixed(with: .white, 0.25)
      let flicker = 0.5 + 0.3 * FX.noise(t * 7, seed: scene) + 0.2 * FX.noise(t * 19, seed: scene &+ 1)
      return base.scaled(flicker)

    case let .disco(rate):
      let x = t * rate
      let color = RGB(hue: FX.hash(Int(x.rounded(.down)) &* 19 &+ 1), saturation: 1)
      return FX.fract(x) < 0.7 ? color : color.scaled(0.08)

    case .breathing478:
      let local = t.truncatingRemainder(dividingBy: 19)
      let low = 0.12
      let level: Double
      if local < 4 {
        level = low + (1 - low) * FX.smooth(local / 4)
      } else if local < 11 {
        level = 1
      } else {
        level = 1 - (1 - low) * FX.smooth((local - 11) / 8)
      }
      let tone = p[0].mixed(with: n > 1 ? p[1] : p[0], level)
      return tone.scaled(level)

    case let .music(style):
      let frame = audio ?? .simulated(at: t)
      switch style {
      case .pulse:
        return at(frame.beats).scaled(0.1 + 0.9 * frame.level)
      case .spectrum:
        let hue = t / 24 + frame.level * 0.3 + Double(frame.beats % 6) / 6
        return RGB(hue: hue, saturation: 1).scaled(0.22 + 0.78 * frame.level)
      case .disco:
        let color = RGB(hue: FX.hash(frame.beats &* 23 &+ 3), saturation: 1)
        return color.scaled(0.12 + 0.88 * exp(-frame.sinceBeat * 4))
      case .strobe:
        return frame.sinceBeat < 0.07 ? p[0] : p[0].scaled(0.02 + 0.1 * frame.level)
      case .mellow:
        let tone = FX.sample(p, at: 0.5 + 0.5 * sin(t / 6))
        return tone.scaled(0.28 + 0.72 * frame.level)
      }
    }
  }
}

/// Small, deterministic math helpers for effects. Everything depends only on time,
/// so previews and strips always show the same thing.
enum FX {
  static func fract(_ x: Double) -> Double { x - x.rounded(.down) }

  static func smooth(_ x: Double) -> Double {
    let t = min(max(x, 0), 1)
    return t * t * (3 - 2 * t)
  }

  static func bump(_ x: Double, center: Double, width: Double) -> Double {
    let distance = abs(x - center) / width
    return distance >= 1 ? 0 : smooth(1 - distance)
  }

  /// Spreads a value that clusters around 0.5 across the full 0…1 range.
  static func stretch(_ x: Double) -> Double {
    min(max((x - 0.5) * 1.9 + 0.5, 0), 1)
  }

  static func hash(_ n: Int) -> Double {
    var x = UInt64(bitPattern: Int64(n)) &+ 0x9E37_79B9_7F4A_7C15
    x = (x ^ (x >> 30)) &* 0xBF58_476D_1CE4_E5B9
    x = (x ^ (x >> 27)) &* 0x94D0_49BB_1331_11EB
    x ^= x >> 31
    return Double(x >> 11) / 9_007_199_254_740_992.0
  }

  static func noise(_ t: Double, seed: Int = 0) -> Double {
    let floorT = t.rounded(.down)
    let i = Int(floorT)
    let a = hash(i &* 131 &+ seed &* 7919)
    let b = hash((i &+ 1) &* 131 &+ seed &* 7919)
    return a + (b - a) * smooth(t - floorT)
  }

  static func fbm(_ t: Double, seed: Int = 0, octaves: Int = 3) -> Double {
    var sum = 0.0
    var amplitude = 0.5
    var frequency = 1.0
    var total = 0.0
    for octave in 0..<octaves {
      sum += noise(t * frequency, seed: seed &+ octave &* 101) * amplitude
      total += amplitude
      amplitude *= 0.5
      frequency *= 2.03
    }
    return sum / total
  }

  /// Blends smoothly along a palette, with x from 0 (first color) to 1 (last color).
  static func sample(_ palette: [RGB], at x: Double) -> RGB {
    guard palette.count > 1 else { return palette.first ?? .off }
    let position = min(max(x, 0), 1) * Double(palette.count - 1)
    let index = min(Int(position), palette.count - 2)
    return palette[index].mixed(with: palette[index + 1], smooth(position - Double(index)))
  }
}
