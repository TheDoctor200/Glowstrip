import SwiftUI

/// A hue and saturation wheel covering every color the strips can show.
struct ColorWheel: View {
  let hue: Double
  let saturation: Double
  var onSelect: (Double, Double) -> Void
  var onCommit: () -> Void

  @State private var isDragging = false
  @State private var detent = 0

  private static let hueColors: [Color] = stride(from: 0.0, through: 1.0, by: 1.0 / 24).map {
    Color(hue: $0, saturation: 1, brightness: 1)
  }

  var body: some View {
    GeometryReader { proxy in
      let side = min(proxy.size.width, proxy.size.height)
      let radius = side / 2
      let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)
      ZStack {
        Circle()
          .fill(AngularGradient(colors: Self.hueColors, center: .center))
          .overlay {
            Circle().fill(
              RadialGradient(colors: [.white, .white.opacity(0)], center: .center, startRadius: 0, endRadius: radius)
            )
          }
          .overlay { Circle().strokeBorder(.white.opacity(0.22), lineWidth: 1) }
          .shadow(color: RGB(hue: hue, saturation: saturation).color.opacity(0.45), radius: 36)
          .frame(width: side, height: side)
          .position(center)

        WheelKnob(color: RGB(hue: hue, saturation: saturation).color, isActive: isDragging)
          .position(knobPosition(center: center, radius: radius))
      }
      .contentShape(Circle())
      .gesture(
        DragGesture(minimumDistance: 0)
          .onChanged { value in
            if !isDragging { isDragging = true }
            let dx = value.location.x - center.x
            let dy = value.location.y - center.y
            var angle = atan2(dy, dx)
            if angle < 0 { angle += 2 * .pi }
            let newHue = angle / (2 * .pi)
            let newSaturation = min(hypot(dx, dy) / radius, 1)
            let newDetent = Int((newHue * 12).rounded()) % 12
            if newDetent != detent { detent = newDetent }
            onSelect(newHue, newSaturation)
          }
          .onEnded { _ in
            isDragging = false
            onCommit()
          }
      )
    }
    .aspectRatio(1, contentMode: .fit)
    .sensoryFeedback(.selection, trigger: detent)
    .sensoryFeedback(.impact(weight: .light), trigger: isDragging) { _, new in new }
    .accessibilityElement()
    .accessibilityLabel("Color wheel")
    .accessibilityValue(
      "\(ColorNamer.name(hue: hue, saturation: saturation)), hue \(Int((hue * 360).rounded())) degrees, saturation \(Int((saturation * 100).rounded())) percent"
    )
    .accessibilityAdjustableAction { direction in
      switch direction {
      case .increment: onSelect(FX.fract(hue + 1.0 / 24), saturation)
      case .decrement: onSelect(FX.fract(hue - 1.0 / 24 + 1), saturation)
      @unknown default: break
      }
      onCommit()
    }
    .accessibilityAction(named: "More saturated") {
      onSelect(hue, min(saturation + 0.1, 1))
      onCommit()
    }
    .accessibilityAction(named: "Less saturated") {
      onSelect(hue, max(saturation - 0.1, 0))
      onCommit()
    }
  }

  private func knobPosition(center: CGPoint, radius: CGFloat) -> CGPoint {
    let angle = hue * 2 * Double.pi
    let distance = saturation * Double(radius)
    return CGPoint(x: Double(center.x) + cos(angle) * distance, y: Double(center.y) + sin(angle) * distance)
  }
}

/// A wheel of whites from cool daylight at the top to candlelight at the bottom.
struct WhiteWheel: View {
  let point: CGPoint
  var onSelect: (CGPoint) -> Void
  var onCommit: () -> Void

  @State private var isDragging = false
  @State private var detent = 0

  private static let stops: [Gradient.Stop] = (0...12).map { index in
    let t = Double(index) / 12
    return Gradient.Stop(color: RGB.kelvin(WhiteScale.kelvin(forT: t)).color, location: t)
  }

  private var kelvin: Double { WhiteScale.kelvin(forY: point.y) }

  var body: some View {
    GeometryReader { proxy in
      let side = min(proxy.size.width, proxy.size.height)
      let radius = side / 2
      let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)
      ZStack {
        Circle()
          .fill(LinearGradient(stops: Self.stops, startPoint: .top, endPoint: .bottom))
          .overlay { Circle().strokeBorder(.white.opacity(0.22), lineWidth: 1) }
          .shadow(color: RGB.kelvin(kelvin).color.opacity(0.4), radius: 36)
          .frame(width: side, height: side)
          .position(center)

        WheelKnob(color: RGB.kelvin(kelvin).color, isActive: isDragging)
          .position(x: center.x + point.x * radius, y: center.y + point.y * radius)
      }
      .contentShape(Circle())
      .gesture(
        DragGesture(minimumDistance: 0)
          .onChanged { value in
            if !isDragging { isDragging = true }
            var x = (value.location.x - center.x) / radius
            var y = (value.location.y - center.y) / radius
            let length = hypot(x, y)
            if length > 1 {
              x /= length
              y /= length
            }
            let newDetent = Int((y * 6).rounded())
            if newDetent != detent { detent = newDetent }
            onSelect(CGPoint(x: x, y: y))
          }
          .onEnded { _ in
            isDragging = false
            onCommit()
          }
      )
    }
    .aspectRatio(1, contentMode: .fit)
    .sensoryFeedback(.selection, trigger: detent)
    .sensoryFeedback(.impact(weight: .light), trigger: isDragging) { _, new in new }
    .accessibilityElement()
    .accessibilityLabel("White temperature wheel")
    .accessibilityValue("\(WhiteScale.name(for: kelvin)), \(Int(kelvin.rounded())) kelvin")
    .accessibilityAdjustableAction { direction in
      let step = 0.12
      switch direction {
      case .increment: onSelect(CGPoint(x: 0, y: max(point.y - step, -1)))
      case .decrement: onSelect(CGPoint(x: 0, y: min(point.y + step, 1)))
      @unknown default: break
      }
      onCommit()
    }
  }
}

struct WheelKnob: View {
  let color: Color
  let isActive: Bool

  var body: some View {
    Circle()
      .fill(color)
      .frame(width: 28, height: 28)
      .padding(5)
      .background(Circle().fill(.white))
      .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
      .scaleEffect(isActive ? 1.4 : 1)
      .animation(.spring(response: 0.3, dampingFraction: 0.62), value: isActive)
      .allowsHitTesting(false)
  }
}
