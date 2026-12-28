import AppKit

/// Keeps Glowstrip running in the menu bar after its window is closed, so schedules and effects go on.
final class AppDelegate: NSObject, NSApplicationDelegate {
  private var background: (any NSObjectProtocol)?

  private var showsMenuBar: Bool {
    UserDefaults.standard.object(forKey: MacSettings.showsMenuBar) as? Bool ?? true
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    // Otherwise macOS slows the app down while no window shows, and controllers that need to hear from
    // it regularly hang up. The Mac may still go to sleep.
    background = ProcessInfo.processInfo.beginActivity(
      options: .userInitiatedAllowingIdleSystemSleep, reason: "Keeping LED strips connected and on schedule")

    let center = NotificationCenter.default
    center.addObserver(self, selector: #selector(windowWillClose), name: NSWindow.willCloseNotification, object: nil)
    center.addObserver(self, selector: #selector(windowDidBecomeKey), name: NSWindow.didBecomeKeyNotification, object: nil)
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)

    // Opened by macOS after logging in: stay out of the way in the menu bar.
    if Self.wasOpenedAtLogin, showsMenuBar {
      DispatchQueue.main.async { NSApp.windows.first(where: Self.isMain)?.close() }
    }
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { !showsMenuBar }

  private static var wasOpenedAtLogin: Bool {
    guard let event = NSAppleEventManager.shared().currentAppleEvent, event.eventID == kAEOpenApplication else { return false }
    return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
  }

  private static func isMain(_ window: NSWindow) -> Bool {
    window.identifier?.rawValue.hasPrefix(MacWindow.main) == true
  }

  /// Without its window, Glowstrip leaves the Dock too.
  @objc private func windowWillClose(_ notification: Notification) {
    guard let window = notification.object as? NSWindow, Self.isMain(window), showsMenuBar else { return }
    DispatchQueue.main.async { NSApp.setActivationPolicy(.accessory) }
  }

  @objc private func windowDidBecomeKey(_ notification: Notification) {
    guard let window = notification.object as? NSWindow, Self.isMain(window) else { return }
    if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
  }

  /// Bluetooth connections don't survive sleep, and times may have passed.
  @objc private func didWake() {
    Task { @MainActor in
      try? await Task.sleep(for: .seconds(2))
      LightController.shared.bluetooth.refresh()
      LightController.shared.resumeAfterBackground()
    }
  }
}
