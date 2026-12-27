import SwiftUI

/// One of the app's own icons, from Phosphor Icons. It takes the foreground style and grows with the text size.
struct AppIcon: View {
  private let name: String
  @ScaledMetric private var size: CGFloat

  init(_ name: String, size: CGFloat = 22) {
    self.name = name
    _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
  }

  var body: some View {
    Image("Icons/\(name)")
      .resizable()
      .scaledToFit()
      .frame(width: size, height: size)
      .accessibilityHidden(true)
  }
}
