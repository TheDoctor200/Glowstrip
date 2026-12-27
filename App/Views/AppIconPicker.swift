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

/// Lets the person choose the app's Home Screen icon.
struct AppIconPicker: View {
  @Environment(\.dismiss) private var dismiss
  @State private var currentIcon = UIApplication.shared.alternateIconName
  @State private var errorMessage: String?

  var body: some View {
    NavigationStack {
      ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 16)], spacing: 22) {
          ForEach(AppIconOption.all) { option in
            iconButton(option)
          }
        }
        .padding(20)
      }
      .navigationTitle("App Icon")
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

  private func iconButton(_ option: AppIconOption) -> some View {
    let isSelected = currentIcon == option.iconName
    return Button {
      choose(option)
    } label: {
      VStack(spacing: 8) {
        Image(option.preview)
          .resizable()
          .scaledToFit()
          .frame(width: 72, height: 72)
          .clipShape(.rect(cornerRadius: 16, style: .continuous))
          .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
              .strokeBorder(isSelected ? Color.accentColor : Color.white.opacity(0.15), lineWidth: isSelected ? 3 : 1)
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
