import SwiftUI

/// A color with red, green and blue components from 0 to 1, in the same sRGB space the screen uses.
struct RGB: Hashable, Codable, Sendable {
  var r: Double
  var g: Double
  var b: Double

  init(_ r: Double, _ g: Double, _ b: Double) {
    self.r = r
    self.g = g
    self.b = b
  }

  /// Creates a color from a hue (0…1, wrapping around), a saturation and a value.
  init(hue: Double, saturation: Double, value: Double = 1) {
    let h = (hue - hue.rounded(.down)) * 6
    let s = min(max(saturation, 0), 1)
    let v = min(max(value, 0), 1)
    let sector = Int(h) % 6
    let f = h - h.rounded(.down)
    let p = v * (1 - s)
    let q = v * (1 - s * f)
    let t = v * (1 - s * (1 - f))
    switch sector {
    case 0: self.init(v, t, p)
    case 1: self.init(q, v, p)
    case 2: self.init(p, v, t)
    case 3: self.init(p, q, v)
    case 4: self.init(t, p, v)
    default: self.init(v, p, q)
    }
  }

  var hsv: (hue: Double, saturation: Double, value: Double) {
    let maxValue = max(r, g, b)
    let delta = maxValue - min(r, g, b)
    var hue = 0.0
    if delta > 0 {
      if maxValue == r {
        hue = (g - b) / delta
      } else if maxValue == g {
        hue = 2 + (b - r) / delta
      } else {
        hue = 4 + (r - g) / delta
      }
      hue /= 6
      if hue < 0 { hue += 1 }
    }
    return (hue, maxValue > 0 ? delta / maxValue : 0, maxValue)
  }

  var clamped: RGB {
    RGB(min(max(r, 0), 1), min(max(g, 0), 1), min(max(b, 0), 1))
  }

  func scaled(_ factor: Double) -> RGB {
    RGB(r * factor, g * factor, b * factor)
  }

  func mixed(with other: RGB, _ amount: Double) -> RGB {
    let t = min(max(amount, 0), 1)
    return RGB(r + (other.r - r) * t, g + (other.g - g) * t, b + (other.b - b) * t)
  }

  var color: Color { Color(red: r, green: g, blue: b) }

  var hex: String {
    let c = clamped
    return String(
      format: "#%02X%02X%02X",
      Int((c.r * 255).rounded()), Int((c.g * 255).rounded()), Int((c.b * 255).rounded())
    )
  }

  /// The same hue and saturation at full value, so very dim colors still read on screen.
  var vivid: RGB {
    let peak = max(r, g, b)
    return peak > 0.001 ? scaled(1 / peak) : RGB(0.35, 0.35, 0.38)
  }

  /// Approximates the light of a black-body source, for warm and cool whites.
  static func kelvin(_ kelvin: Double) -> RGB {
    let t = min(max(kelvin, 1000), 40_000) / 100
    let red: Double
    let green: Double
    let blue: Double
    if t <= 66 {
      red = 255
      green = 99.4708025861 * log(t) - 161.1195681661
      blue = t <= 19 ? 0 : 138.5177312231 * log(t - 10) - 305.0447927307
    } else {
      red = 329.698727446 * pow(t - 60, -0.1332047592)
      green = 288.1221695283 * pow(t - 60, -0.0755148492)
      blue = 255
    }
    return RGB(red / 255, green / 255, blue / 255).clamped
  }
}

// MARK: - Named colors

extension RGB {
  static let off = RGB(0, 0, 0)
  static let white = RGB(1, 1, 1)
  static let red = RGB(1, 0, 0)
  static let green = RGB(0, 1, 0)
  static let blue = RGB(0, 0, 1)
  static let yellow = RGB(1, 1, 0)
  static let cyan = RGB(0, 1, 1)
  static let magenta = RGB(1, 0, 1)

  static let orange = RGB(1, 0.45, 0)
  static let amber = RGB(1, 0.66, 0.08)
  static let gold = RGB(1, 0.8, 0.25)
  static let candle = RGB(1, 0.52, 0.12)
  static let ember = RGB(0.85, 0.16, 0.02)
  static let crimson = RGB(0.86, 0.04, 0.16)
  static let coral = RGB(1, 0.42, 0.32)
  static let peach = RGB(1, 0.62, 0.46)
  static let pink = RGB(1, 0.42, 0.7)
  static let hotPink = RGB(1, 0.08, 0.55)
  static let rose = RGB(1, 0.25, 0.42)
  static let purple = RGB(0.62, 0.12, 1)
  static let violet = RGB(0.45, 0.2, 1)
  static let indigo = RGB(0.24, 0.1, 0.86)
  static let lavender = RGB(0.72, 0.58, 1)
  static let electric = RGB(0.15, 0.35, 1)
  static let deepBlue = RGB(0, 0.14, 0.62)
  static let navy = RGB(0, 0.05, 0.34)
  static let sky = RGB(0.3, 0.7, 1)
  static let iceBlue = RGB(0.68, 0.9, 1)
  static let aqua = RGB(0.1, 0.9, 1)
  static let teal = RGB(0, 0.78, 0.68)
  static let mint = RGB(0.42, 1, 0.7)
  static let lime = RGB(0.62, 1, 0)
  static let forest = RGB(0.05, 0.52, 0.14)
  static let warmWhite = RGB.kelvin(2700)
}

// MARK: - Color order

/// The order in which a strip's LEDs are wired. Cheap strips often swap red, green and blue.
enum ColorOrder: String, Codable, CaseIterable, Identifiable, Sendable {
  case rgb, rbg, grb, gbr, brg, bgr

  var id: String { rawValue }
  var label: String { rawValue.uppercased() }

  func arrange(_ channels: (UInt8, UInt8, UInt8)) -> (UInt8, UInt8, UInt8) {
    let (r, g, b) = channels
    switch self {
    case .rgb: return (r, g, b)
    case .rbg: return (r, b, g)
    case .grb: return (g, r, b)
    case .gbr: return (g, b, r)
    case .brg: return (b, r, g)
    case .bgr: return (b, g, r)
    }
  }
}

// MARK: - Names

enum ColorNamer {
  private static let hueNames: [(limit: Double, name: String)] = [
    (0.025, "Red"), (0.06, "Scarlet"), (0.1, "Orange"), (0.135, "Amber"), (0.18, "Yellow"),
    (0.24, "Lime"), (0.375, "Green"), (0.44, "Emerald"), (0.48, "Turquoise"), (0.52, "Cyan"),
    (0.58, "Sky Blue"), (0.68, "Blue"), (0.72, "Indigo"), (0.78, "Violet"), (0.82, "Purple"),
    (0.875, "Magenta"), (0.93, "Pink"), (0.975, "Rose"), (1.01, "Red"),
  ]

  static func name(hue: Double, saturation: Double) -> String {
    if saturation < 0.08 { return "White" }
    let base = hueNames.first { hue <= $0.limit }?.name ?? "Red"
    if saturation < 0.35 { return "Pale \(base)" }
    if saturation < 0.65 { return "Soft \(base)" }
    return base
  }
}

/// Maps positions on the white wheel to color temperatures. The scale is logarithmic,
/// so warm and cool whites get equal room, meeting at a soft white in the middle.
enum WhiteScale {
  static let coolest = 8000.0
  static let warmest = 1800.0

  /// `t` runs from 0 at the cool top of the wheel to 1 at the warm bottom.
  static func kelvin(forT t: Double) -> Double {
    exp(log(coolest) + (log(warmest) - log(coolest)) * min(max(t, 0), 1))
  }

  /// `y` runs from -1 at the top of the wheel to 1 at the bottom.
  static func kelvin(forY y: Double) -> Double {
    kelvin(forT: (y + 1) / 2)
  }

  static func y(forKelvin kelvin: Double) -> Double {
    let t = (log(kelvin) - log(coolest)) / (log(warmest) - log(coolest))
    return min(max(t, 0), 1) * 2 - 1
  }

  static func name(for kelvin: Double) -> String {
    switch kelvin {
    case ..<2200: "Candlelight"
    case ..<2900: "Warm White"
    case ..<3500: "Soft White"
    case ..<4500: "Neutral White"
    case ..<5800: "Daylight"
    default: "Cool Daylight"
    }
  }

  static let presets: [(name: String, kelvin: Double)] = [
    ("Candle", 1900), ("Warm", 2700), ("Soft", 3000), ("Neutral", 4000), ("Daylight", 5000), ("Cool", 6500),
  ]
}
