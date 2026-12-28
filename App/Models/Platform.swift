import SwiftUI

/// What differs between Glowstrip on the iPhone and on the Mac.
enum Platform {
  #if os(iOS)
  static let device = "iPhone"
  static let symbol = "iphone"
  static let tap = "Tap"
  static let dragHint = " by its handle"
  /// How far rows without the usual margins keep their content from the edge.
  static let listRowInset: CGFloat = 16
  static let rowSeparators = Visibility.automatic
  static let addSongsHint = "Add songs from your music library or Files, and your strips will pulse along."
  static let microphoneSettingsPath = "Settings › Apps › Glowstrip"
  #else
  static let device = "Mac"
  static let symbol = "macbook"
  static let tap = "Click"
  static let dragHint = ""
  static let listRowInset: CGFloat = 0
  static let rowSeparators = Visibility.hidden
  static let addSongsHint = "Add audio files or drag them here, and your strips will pulse along."
  static let microphoneSettingsPath = "System Settings › Privacy & Security › Microphone"
  #endif

  /// The system's version, such as "26.2".
  static var systemVersion: String {
    let version = ProcessInfo.processInfo.operatingSystemVersion
    return "\(version.majorVersion).\(version.minorVersion)" + (version.patchVersion > 0 ? ".\(version.patchVersion)" : "")
  }
}

/// Places in the system's settings that Glowstrip sends people to.
enum SystemSettings {
  case app, bluetooth, notifications

  @MainActor var url: URL? {
    #if os(iOS)
    switch self {
    case .app, .bluetooth: URL(string: UIApplication.openSettingsURLString)
    case .notifications: URL(string: UIApplication.openNotificationSettingsURLString)
    }
    #else
    switch self {
    case .app: URL(string: "x-apple.systempreferences:com.apple.preference.security")
    case .bluetooth: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth")
    case .notifications: URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")
    }
    #endif
  }
}
