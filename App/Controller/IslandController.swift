import ActivityKit
import Observation
import UIKit

/// Shows the strips in the Dynamic Island and on the Lock Screen while they're on.
///
/// iOS only lets the app add this while it's open, or while one of its shortcuts runs. After that it can
/// be changed at any time.
@MainActor
@Observable
final class IslandController {
  private typealias LightsActivity = Activity<LightsActivityAttributes>
  private typealias State = LightsActivityAttributes.ContentState

  /// Whether the person wants to see it.
  private(set) var isEnabled = UserDefaults.standard.object(forKey: Keys.isEnabled) as? Bool ?? true
  /// Whether Live Activities are allowed for Glowstrip in Settings.
  private(set) var isAllowed = ActivityAuthorizationInfo().areActivitiesEnabled

  @ObservationIgnored private unowned let lights: LightController
  @ObservationIgnored private var activity: LightsActivity?
  @ObservationIgnored private var shown: State?
  /// Whether the strips have connected since the app started, or had enough time to. Until then a missing
  /// connection says nothing: iOS may have only just started the app in the background.
  private var knowsConnection = false
  /// The person swiped it away, so it stays away until they open the app again.
  @ObservationIgnored private var isDismissed = false
  @ObservationIgnored private var lastUpdate: Task<Void, Never>?
  @ObservationIgnored private var farewell: Task<Void, Never>?
  @ObservationIgnored private var farewellAssertion = UIBackgroundTaskIdentifier.invalid

  private enum Keys {
    static let isEnabled = "island.isEnabled"
  }

  init(lights: LightController) {
    self.lights = lights
  }

  func start() {
    // One may be left from before the app was closed.
    let existing = LightsActivity.activities.filter { $0.activityState == .active || $0.activityState == .stale }
    if isEnabled, let first = existing.first { adopt(first) }
    for old in existing where old.id != activity?.id {
      Task { await old.end(nil, dismissalPolicy: .immediate) }
    }
    Task { @MainActor [weak self] in
      for await isAllowed in ActivityAuthorizationInfo().activityEnablementUpdates {
        self?.isAllowed = isAllowed
      }
    }
    Task { @MainActor [weak self] in
      try? await Task.sleep(for: .seconds(10))
      self?.knowsConnection = true
    }
    track()
  }

  func setEnabled(_ value: Bool) {
    isEnabled = value
    UserDefaults.standard.set(value, forKey: Keys.isEnabled)
    isDismissed = false
    Task { await refresh() }
  }

  func appDidOpen() {
    isDismissed = false
    Task { await refresh() }
  }

  /// Brings it up to date right away. A running shortcut may also add it with the app closed.
  func refresh(fromShortcut: Bool = false) async {
    let previous = lastUpdate
    let update = Task { @MainActor [weak self] in
      await previous?.value
      await self?.update(canStart: fromShortcut || UIApplication.shared.applicationState != .background)
    }
    lastUpdate = update
    await update.value
  }

  // MARK: Following the lights

  /// Follows every change to what's shown, a few times a second at most.
  private func track() {
    withObservationTracking {
      _ = state
    } onChange: { [weak self] in
      Task { @MainActor in
        try? await Task.sleep(for: .milliseconds(400))
        guard let self else { return }
        self.track()
        await self.refresh()
      }
    }
  }

  private var isReachable: Bool { lights.targets.contains(where: \.isReady) }

  private var state: State {
    let ready = lights.targets.filter(\.isReady)
    let names = ready.isEmpty ? lights.targets : ready
    let effect = lights.activeEffect
    let colors = effect.map { Array($0.swatches.prefix(5)) } ?? [lights.staticColor]
    return State(
      status: ready.isEmpty && knowsConnection ? .unreachable : (lights.isOn ? .on : .off),
      title: effect?.name ?? lights.colorName,
      strips: names.count == 1 ? names[0].name : "\(names.count) strips",
      colors: colors.map(\.packed),
      brightness: Int((lights.brightness * 100).rounded())
    )
  }

  private func update(canStart: Bool) async {
    guard isEnabled else {
      await end()
      return
    }
    if isReachable, !knowsConnection { knowsConnection = true }
    let state = state
    if let activity {
      if state.status != .on, UIApplication.shared.applicationState != .background {
        await end()
        return
      }
      if state.status == .on { cancelFarewell() } else { startFarewell() }
      guard state != shown else { return }
      shown = state
      await activity.update(ActivityContent(state: state, staleDate: nil))
    } else if state.status == .on, isReachable, canStart, isAllowed, !isDismissed {
      guard let new = try? LightsActivity.request(
        attributes: LightsActivityAttributes(), content: ActivityContent(state: state, staleDate: nil))
      else { return }
      adopt(new)
      shown = state
    }
  }

  private func adopt(_ new: LightsActivity) {
    activity = new
    Task { @MainActor [weak self] in
      for await change in new.activityStateUpdates where change == .dismissed || change == .ended {
        guard let self, self.activity?.id == new.id else { return }
        self.activity = nil
        self.shown = nil
        self.isDismissed = true
        self.cancelFarewell()
        return
      }
    }
  }

  private func end() async {
    cancelFarewell()
    guard let activity else { return }
    self.activity = nil
    shown = nil
    await activity.end(nil, dismissalPolicy: .immediate)
  }

  // MARK: Farewell

  /// Once the strips are off or out of reach, stays a moment longer so they can be switched on again.
  private func startFarewell() {
    guard farewell == nil else { return }
    farewellAssertion = UIApplication.shared.beginBackgroundTask { [weak self] in
      MainActor.assumeIsolated { self?.cancelFarewell() }
    }
    farewell = Task { @MainActor [weak self] in
      try? await Task.sleep(for: .seconds(15))
      guard !Task.isCancelled, let self, let activity = self.activity else { return }
      self.activity = nil
      self.shown = nil
      await activity.end(nil, dismissalPolicy: .immediate)
      self.cancelFarewell()
    }
  }

  private func cancelFarewell() {
    farewell?.cancel()
    farewell = nil
    guard farewellAssertion != .invalid else { return }
    UIApplication.shared.endBackgroundTask(farewellAssertion)
    farewellAssertion = .invalid
  }
}

private extension RGB {
  /// The color as 0xRRGGBB.
  var packed: UInt32 {
    let c = clamped
    return [c.r, c.g, c.b].reduce(0) { $0 << 8 | UInt32(($1 * 255).rounded()) }
  }
}
