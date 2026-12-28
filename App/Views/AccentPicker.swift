import SwiftUI

/// Chooses the app's accent color.
struct AccentPicker: View {
  @Environment(\.appAccent) private var accent
  @AppStorage(AppAccent.storageKey) private var accentHex = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Accent Color")
        .font(.headline)
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 40), spacing: 10)], spacing: 12) {
        ForEach(AppAccent.presets, id: \.name) { preset in
          accentSwatch(name: preset.name, hex: preset.hex)
        }
        ColorPicker(
          "Custom Color",
          selection: Binding(get: { accent }, set: { accentHex = AppAccent.hex(of: $0) }),
          supportsOpacity: false
        )
        .labelsHidden()
        .frame(width: 40, height: 40)
      }
    }
  }

  private func accentSwatch(name: String, hex: String) -> some View {
    let isSelected = accentHex == hex
    return Button {
      accentHex = hex
    } label: {
      Circle()
        .fill(AppAccent.color(forHex: hex))
        .frame(width: 32, height: 32)
        .overlay {
          if isSelected {
            Image(systemName: "checkmark")
              .font(.footnote.weight(.bold))
              .foregroundStyle(.white)
          }
        }
        .padding(4)
        .overlay { Circle().strokeBorder(.white.opacity(isSelected ? 0.9 : 0), lineWidth: 2) }
        .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(name)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .sensoryFeedback(.selection, trigger: isSelected) { _, new in new }
  }
}
