import AppIntents
import SwiftUI
import UIKit

/// One of the icons Glowstrip can show on the Home Screen.
struct AppIconOption: Identifiable {
  let name: String
  /// The alternate icon's name, or nil for the main icon.
  let iconName: String?

  var id: String { name }
  var preview: String { "IconPreview-\(name)" }

  static let all: [AppIconOption] = [
    AppIconOption(name: "Default", iconName: nil),
    AppIconOption(name: "Sunset", iconName: "AppIcon-Sunset"),
    AppIconOption(name: "Ocean", iconName: "AppIcon-Ocean"),
    AppIconOption(name: "Mint", iconName: "AppIcon-Mint"),
    AppIconOption(name: "Neon", iconName: "AppIcon-Neon"),
    AppIconOption(name: "Sparkle", iconName: "AppIcon-Sparkle"),
    AppIconOption(name: "Midnight", iconName: "AppIcon-Midnight"),
    AppIconOption(name: "Daylight", iconName: "AppIcon-Daylight"),
  ]
}

/// The Dynamic Island, shortcuts, and the app's accent color and Home Screen icon.
struct SettingsView: View {
  @Environment(LightController.self) private var lights
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL
  @Environment(\.appAccent) private var accent
  @AppStorage(AppAccent.storageKey) private var accentHex = ""
  @AppStorage(ShortcutRunner.enabledKey) private var allowsShortcuts = true
  @State private var currentIcon = UIApplication.shared.alternateIconName
  @State private var errorMessage: String?

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 28) {
          islandSection
          shortcutsSection
          accentSection
          iconSection
        }
        .padding(20)
      }
      .navigationTitle("Settings")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }
        }
      }
      .alert("Couldn’t Change the Icon", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
        Button("OK", role: .cancel) {}
      } message: {
        Text(errorMessage ?? "")
      }
    }
    .presentationDetents([.medium, .large])
  }

  // MARK: Dynamic Island and Shortcuts

  private var islandSection: some View {
    VStack(alignment: .leading, spacing: 8) {
      Toggle("Dynamic Island", isOn: Binding(get: { lights.island.isEnabled }, set: { lights.island.setEnabled($0) }))
        .font(.headline)
      Text("While your strips are on, control them from the Dynamic Island and the Lock Screen.")
        .font(.subheadline)
        .foregroundStyle(.secondary)
      if lights.island.isEnabled, !lights.island.isAllowed {
        Button("Allow Live Activities in Settings") {
          if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        }
        .font(.subheadline.weight(.semibold))
      }
    }
  }

  private var shortcutsSection: some View {
    VStack(alignment: .leading, spacing: 8) {
      Toggle("Siri & Shortcuts", isOn: $allowsShortcuts)
        .font(.headline)
      Text("Switch strips, colors, brightness and effects with Siri, the Shortcuts app and automations.")
        .font(.subheadline)
        .foregroundStyle(.secondary)
      if allowsShortcuts {
        ShortcutsLink()
          .shortcutsLinkStyle(.dark)
          .padding(.top, 4)
      }
    }
  }

  // MARK: Accent color

  private var accentSection: some View {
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

  // MARK: App icon

  private var iconSection: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("App Icon")
        .font(.headline)
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 12)], spacing: 18) {
        ForEach(AppIconOption.all) { option in
          iconButton(option)
        }
      }
    }
  }

  private func iconButton(_ option: AppIconOption) -> some View {
    let isSelected = currentIcon == option.iconName
    return Button {
      choose(option)
    } label: {
      VStack(spacing: 8) {
        Image(option.preview)
          .resizable()
          .scaledToFit()
          .frame(width: 64, height: 64)
          .clipShape(.rect(cornerRadius: 14, style: .continuous))
          .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
              .strokeBorder(isSelected ? accent : Color.white.opacity(0.15), lineWidth: isSelected ? 3 : 1)
              .padding(isSelected ? -5 : 0)
          }
          .padding(5)
        Text(option.name)
          .font(.subheadline.weight(isSelected ? .semibold : .regular))
          .foregroundStyle(isSelected ? Color.primary : Color.secondary)
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityLabel("\(option.name) icon")
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .sensoryFeedback(.selection, trigger: isSelected) { _, new in new }
  }

  private func choose(_ option: AppIconOption) {
    guard option.iconName != currentIcon, UIApplication.shared.supportsAlternateIcons else { return }
    Task {
      do {
        try await UIApplication.shared.setAlternateIconName(option.iconName)
        currentIcon = option.iconName
      } catch {
        errorMessage = error.localizedDescription
      }
    }
  }
}
