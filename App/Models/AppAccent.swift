import SwiftUI

extension EnvironmentValues {
  /// The accent color the person chose, for views that need the color itself, such as glass tints.
  @Entry var appAccent: Color = AppAccent.defaultColor
}

/// The app's accent color, saved as a hex string. An empty string means the default violet.
enum AppAccent {
  static let storageKey = "appearance.accent"
  /// The violet from the asset catalog. `Color.accentColor` would follow whatever tint is applied.
  static let defaultColor = Color("AccentColor")

  static let presets: [(name: String, hex: String)] = [
    ("Violet", ""), ("Pink", "#FF4FA3"), ("Red", "#FF453A"), ("Orange", "#FF9F0A"),
    ("Yellow", "#FFD60A"), ("Green", "#30D158"), ("Blue", "#0A84FF"),
  ]

  static func color(forHex hex: String) -> Color {
    rgb(fromHex: hex)?.color ?? defaultColor
  }

  static func rgb(fromHex hex: String) -> RGB? {
    let digits = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
    guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
    return RGB(Double((value >> 16) & 0xFF) / 255, Double((value >> 8) & 0xFF) / 255, Double(value & 0xFF) / 255)
  }

  static func hex(of color: Color) -> String {
    #if os(iOS)
    var red: CGFloat = 0
    var green: CGFloat = 0
    var blue: CGFloat = 0
    var alpha: CGFloat = 0
    UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
    return RGB(Double(red), Double(green), Double(blue)).hex
    #else
    guard let color = NSColor(color).usingColorSpace(.sRGB) else { return "" }
    return RGB(color.redComponent, color.greenComponent, color.blueComponent).hex
    #endif
  }
}
