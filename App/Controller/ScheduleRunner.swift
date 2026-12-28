import Foundation
import Observation
import UserNotifications

/// Carries out the strips' schedules.
///
/// Controllers with their own clock get the times stored in them, so they switch by themselves. For the
/// rest, the app switches the strip when it's running. iOS doesn't let a closed app do that, so for those
/// strips a notification offers to do it with one tap.
@MainActor
@Observable
final class ScheduleRunner: NSObject {
  /// Whether notifications are turned off, so strips without their own clock only follow while the app runs.
  private(set) var isMissingNotifications = false

  @ObservationIgnored private unowned let lights: LightController
  @ObservationIgnored private var loop: Task<Void, Never>?
  /// What each connected controller currently has stored.
  @ObservationIgnored private var stored: [UUID: ControllerTimers] = [:]
  @ObservationIgnored private var notificationUpdate: Task<Void, Never>?

  private enum Notifications {
    static let turnOn = "schedule.on"
    static let turnOff = "schedule.off"
    static let deviceKey = "device"
    static let prefix = "schedule."
    /// iOS keeps at most 64 pending notifications per app.
    static let limit = 60
  }

  init(lights: LightController) {
    self.lights = lights
    super.init()
  }

  func start() {
    let center = UNUserNotificationCenter.current()
    center.delegate = self
    center.setNotificationCategories([
      UNNotificationCategory(
        identifier: Notifications.turnOn, actions: [UNNotificationAction(identifier: Notifications.turnOn, title: "Turn On")],
        intentIdentifiers: []),
      UNNotificationCategory(
        identifier: Notifications.turnOff, actions: [UNNotificationAction(identifier: Notifications.turnOff, title: "Turn Off")],
        intentIdentifiers: []),
    ])
    restart()
    refreshNotifications(asksForPermission: false)
  }

  // MARK: Changes

  /// Adds a profile, or replaces the one with the same ID.
  func save(_ profile: ScheduleProfile, for device: LightDevice) {
    if let index = device.schedules.firstIndex(where: { $0.id == profile.id }) {
      device.schedules[index] = profile
    } else {
      device.schedules.append(profile)
    }
    scheduleChanged(for: device)
  }

  func delete(_ profile: ScheduleProfile, from device: LightDevice) {
    device.schedules.removeAll { $0.id == profile.id }
    scheduleChanged(for: device)
  }

  /// Gives other strips a copy of a profile.
  func copy(_ profile: ScheduleProfile, to device: LightDevice) {
    var copy = profile
    copy.id = UUID()
    save(copy, for: device)
  }

  private func scheduleChanged(for device: LightDevice) {
    // Times that passed before the change don't count.
    device.scheduleCheckedAt = .now
    device.scheduledPower = nil
    lights.bluetooth.save()
    storeTimers(in: device)
    restart()
    refreshNotifications(asksForPermission: true)
  }

  func forget(_ device: LightDevice) {
    stored[device.id] = nil
    // Leave nothing behind that keeps switching the strip.
    clearTimers(in: device)
    device.schedules = []
    refreshNotifications(asksForPermission: false)
  }

  // MARK: Running

  /// Events across all of a strip's profiles.
  static func events(of device: LightDevice) -> Set<ScheduleEvent> {
    Set(device.schedules.flatMap(\.events))
  }

  func nextEvent(for device: LightDevice) -> ScheduleTimeline.Occurrence? {
    ScheduleTimeline.next(Self.events(of: device), after: .now)
  }

  /// Events the strip can't carry out by itself.
  func appEvents(of device: LightDevice) -> Set<ScheduleEvent> {
    let events = Self.events(of: device)
    return device.family.hasControllerTimers ? ControllerTimers(events: events, after: .now).remaining : events
  }

  private func restart() {
    loop?.cancel()
    guard lights.devices.contains(where: { !Self.events(of: $0).isEmpty }) else { return }
    loop = Task { @MainActor [weak self] in
      while !Task.isCancelled {
        guard let self else { return }
        self.runDueEvents()
        let next = self.lights.devices.compactMap { self.nextEvent(for: $0)?.date }.min()
        // Check at least once a minute, in case the clock or time zone changes.
        let wait = min(max(next?.timeIntervalSinceNow ?? 60, 0.2), 60)
        try? await Task.sleep(for: .seconds(wait))
      }
    }
  }

  /// Switches the strips whose time has come, including times that passed while the app was closed.
  func runDueEvents(now: Date = .now) {
    var hasChanged = false
    for device in lights.devices {
      let events = Self.events(of: device)
      guard !events.isEmpty else { continue }
      if now < device.scheduleCheckedAt { device.scheduleCheckedAt = now }
      guard let due = ScheduleTimeline.latest(events, after: device.scheduleCheckedAt, through: now) else { continue }
      device.scheduleCheckedAt = now
      hasChanged = true
      // A controller that already switched by itself may have been changed since then, so leave it alone.
      let isLate = now.timeIntervalSince(due.date) > 90
      let isDone = isLate && device.hasStoredTimers && !appEvents(of: device).contains(due.event)
      lights.applySchedule(due.event.turnsOn, to: device, isDone: isDone)
      // With several profiles, the controller takes the next times as soon as these have passed.
      storeTimers(in: device)
    }
    if hasChanged { lights.bluetooth.save() }
  }

  // MARK: Controller timers

  /// Stores a strip's next times in its controller, if it has a clock of its own.
  func storeTimers(in device: LightDevice, setsClock: Bool = false) {
    guard device.isReady, device.family.hasControllerTimers else { return }
    let events = Self.events(of: device)
    guard !events.isEmpty else {
      clearTimers(in: device)
      return
    }
    let timers = ControllerTimers(events: events, after: .now)
    guard setsClock || stored[device.id] != timers else { return }
    var frames = [LEDCommand.clock(.now, family: device.family)]
    for (on, slot) in [(true, timers.on), (false, timers.off)] {
      // Leave an unused time alone unless it's one of ours: it may come from the controller's original app.
      guard slot != nil || device.hasStoredTimers else { continue }
      frames.append(LEDCommand.timer(on: on, minute: slot?.minute, weekdays: slot?.weekdays ?? [], family: device.family))
    }
    lights.bluetooth.enqueue(frames.compactMap { $0 }, to: device)
    stored[device.id] = timers
    if !device.hasStoredTimers {
      device.hasStoredTimers = true
      lights.bluetooth.save()
    }
  }

  /// Clears only what Glowstrip stored, so times set in the controller's original app stay.
  private func clearTimers(in device: LightDevice) {
    guard device.hasStoredTimers, device.isReady else { return }
    let frames = [true, false].compactMap { LEDCommand.timer(on: $0, minute: nil, weekdays: [], family: device.family) }
    lights.bluetooth.enqueue(frames, to: device)
    stored[device.id] = nil
    device.hasStoredTimers = false
    lights.bluetooth.save()
  }

  // MARK: Notifications

  /// Plans the notifications again, one change after the other so that none is left behind.
  private func refreshNotifications(asksForPermission: Bool) {
    let previous = notificationUpdate
    notificationUpdate = Task { @MainActor [weak self] in
      await previous?.value
      await self?.updateNotifications(asksForPermission: asksForPermission)
    }
  }

  private func updateNotifications(asksForPermission: Bool) async {
    let center = UNUserNotificationCenter.current()
    let needed = lights.devices.filter { !appEvents(of: $0).isEmpty }
    var status = await center.notificationSettings().authorizationStatus
    if status == .notDetermined, asksForPermission, !needed.isEmpty {
      _ = try? await center.requestAuthorization(options: [.alert, .sound])
      status = await center.notificationSettings().authorizationStatus
    }
    isMissingNotifications = status == .denied
    let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Notifications.prefix) }
    center.removePendingNotificationRequests(withIdentifiers: old)
    guard status == .authorized || status == .provisional else { return }
    // Read the schedules again: they may have changed while waiting for an answer.
    let requests = lights.devices.flatMap(notificationRequests)
    for request in requests.prefix(Notifications.limit) {
      try? await center.add(request)
    }
  }

  private func notificationRequests(for device: LightDevice) -> [UNNotificationRequest] {
    struct Moment: Hashable {
      var minute: Int
      var turnsOn: Bool
    }
    return Dictionary(grouping: appEvents(of: device)) { Moment(minute: $0.minute, turnsOn: $0.turnsOn) }.flatMap { moment, events in
      let content = UNMutableNotificationContent()
      content.title = device.name
      content.body = moment.turnsOn ? "It’s time to turn on. \(Platform.tap) to switch the strip on." : "It’s time to turn off. \(Platform.tap) to switch the strip off."
      content.categoryIdentifier = moment.turnsOn ? Notifications.turnOn : Notifications.turnOff
      content.userInfo = [Notifications.deviceKey: device.id.uuidString]
      var time = DateComponents(hour: moment.minute / 60, minute: moment.minute % 60)
      let base = "\(Notifications.prefix)\(device.id.uuidString).\(moment.minute).\(moment.turnsOn)"
      func request(_ id: String, _ time: DateComponents) -> UNNotificationRequest {
        UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: time, repeats: true))
      }
      if events.count == 7 { return [request(base, time)] }
      return events.map { event in
        time.weekday = event.weekday.calendarWeekday
        return request("\(base).\(event.weekday.rawValue)", time)
      }
    }
  }

  /// Runs what's due and gives strips that are still connecting time to receive it.
  private func respond(to deviceID: UUID?) async {
    runDueEvents()
    guard let deviceID, let device = lights.device(deviceID) else { return }
    for _ in 0..<40 where device.scheduledPower != nil {
      try? await Task.sleep(for: .milliseconds(500))
    }
    try? await Task.sleep(for: .milliseconds(500))
  }
}

extension ScheduleRunner: UNUserNotificationCenterDelegate {
  // The app is running, so it switches the strip itself.
  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification
  ) async -> UNNotificationPresentationOptions {
    []
  }

  nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
    guard response.actionIdentifier != UNNotificationDismissActionIdentifier else { return }
    let id = (response.notification.request.content.userInfo["device"] as? String).flatMap(UUID.init)
    await respond(to: id)
  }
}
