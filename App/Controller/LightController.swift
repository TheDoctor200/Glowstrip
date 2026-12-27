import SwiftUI
import UIKit
import Observation

enum LightMode: String, CaseIterable, Identifiable {
  case color, white

  var id: String { rawValue }
  var title: String { self == .color ? "Color" : "White" }
}

/// The app's lighting state. It drives every strip that follows the main controls.
@MainActor
@Observable
final class LightController {
  // MARK: State

  private(set) var mode: LightMode = .color
  private(set) var hue = 0.07
  private(set) var saturation = 0.85
  /// The knob position on the white wheel, inside the unit circle.
  private(set) var whitePoint = CGPoint(x: 0, y: 0.35)
  private(set) var brightness = 0.8
  private(set) var isOn = true
  private(set) var effectSpeed = 0.5
  private(set) var activeEffectID: String?
  private(set) var favorites: [RGB] = []

  let bluetooth: BluetoothManager
  let audio = AudioMonitor()

  @ObservationIgnored private var hasInteracted = false
  @ObservationIgnored private var hardwareEffectDevices: Set<UUID> = []
  @ObservationIgnored private var identifying: Set<UUID> = []
  @ObservationIgnored private var effectTask: Task<Void, Never>?
  @ObservationIgnored private var speedTask: Task<Void, Never>?
  @ObservationIgnored private var clockBase = 0.0
  @ObservationIgnored private var clockAnchor = 0.0
  @ObservationIgnored private var tickCount = 0

  private enum Keys {
    static let mode = "control.mode"
    static let hue = "control.hue"
    static let saturation = "control.saturation"
    static let whiteX = "control.whiteX"
    static let whiteY = "control.whiteY"
    static let brightness = "control.brightness"
    static let isOn = "control.isOn"
    static let speed = "control.speed"
    static let favorites = "control.favorites"
  }

  init() {
    bluetooth = BluetoothManager()
    let defaults = UserDefaults.standard
    if let raw = defaults.string(forKey: Keys.mode), let saved = LightMode(rawValue: raw) { mode = saved }
    if defaults.object(forKey: Keys.hue) != nil {
      hue = defaults.double(forKey: Keys.hue)
      saturation = defaults.double(forKey: Keys.saturation)
      whitePoint = CGPoint(x: defaults.double(forKey: Keys.whiteX), y: defaults.double(forKey: Keys.whiteY))
      brightness = min(max(defaults.double(forKey: Keys.brightness), 0.01), 1)
      isOn = defaults.bool(forKey: Keys.isOn)
      effectSpeed = defaults.double(forKey: Keys.speed)
    }
    if let data = defaults.data(forKey: Keys.favorites), let saved = try? JSONDecoder().decode([RGB].self, from: data) {
      favorites = saved
    }
    bluetooth.onDeviceReady = { [weak self] device in
      self?.deviceBecameReady(device)
    }
  }

  // MARK: Derived values

  var devices: [LightDevice] { bluetooth.devices }
  var targets: [LightDevice] { bluetooth.devices.filter(\.isIncluded) }
  var activeEffect: Effect? { activeEffectID.flatMap { Effect.byID[$0] } }
  var kelvin: Double { WhiteScale.kelvin(forY: whitePoint.y) }

  /// The color chosen on the wheel, before brightness.
  var staticColor: RGB {
    mode == .color ? RGB(hue: hue, saturation: saturation) : RGB.kelvin(kelvin)
  }

  var colorName: String {
    mode == .color ? ColorNamer.name(hue: hue, saturation: saturation) : WhiteScale.name(for: kelvin)
  }

  var isCurrentColorFavorite: Bool {
    favorites.contains { $0.hex == staticColor.hex }
  }

  /// What the strips show at `date`, for previews.
  func outputColor(at date: Date) -> RGB {
    guard isOn else { return .off }
    guard let effect = activeEffect else { return staticColor }
    let audioFrame = effect.isMusic ? audio.frame() : nil
    return effect.color(at: effectTime(at: date.timeIntervalSinceReferenceDate), audio: audioFrame)
  }

  /// Whether an effect is streamed from this iPhone rather than run by the controllers.
  var isStreamingEffect: Bool {
    guard let effect = activeEffect, !effect.isStatic else { return false }
    return targets.contains { $0.isReady && !hardwareEffectDevices.contains($0.id) } || targets.isEmpty
  }

  func device(_ id: UUID) -> LightDevice? { bluetooth.device(id) }

  // MARK: Color and white

  func selectColor(hue: Double, saturation: Double) {
    self.hue = hue
    self.saturation = saturation
    mode = .color
    showStaticColor()
  }

  func selectColor(_ color: RGB) {
    let hsv = color.hsv
    selectColor(hue: hsv.hue, saturation: hsv.saturation)
  }

  func selectWhite(point: CGPoint) {
    whitePoint = point
    mode = .white
    showStaticColor()
  }

  func selectWhite(kelvin: Double) {
    selectWhite(point: CGPoint(x: 0, y: WhiteScale.y(forKelvin: kelvin)))
  }

  func setMode(_ newMode: LightMode) {
    guard newMode != mode || activeEffectID != nil else { return }
    mode = newMode
    showStaticColor()
    persist()
  }

  func toggleFavorite() {
    let color = staticColor
    if let index = favorites.firstIndex(where: { $0.hex == color.hex }) {
      favorites.remove(at: index)
    } else {
      favorites.insert(color, at: 0)
    }
    persist()
  }

  func removeFavorite(_ color: RGB) {
    favorites.removeAll { $0.hex == color.hex }
    persist()
  }

  private func showStaticColor() {
    hasInteracted = true
    if activeEffectID != nil { stopEffect(restoreColor: false) }
    if !isOn {
      setPower(true)
      return
    }
    for device in targets { sendStatic(to: device) }
  }

  // MARK: Brightness and power

  func setBrightness(_ value: Double) {
    brightness = min(max(value, 0.01), 1)
    hasInteracted = true
    guard isOn else { return }
    if let effect = activeEffect {
      let percent = Int((brightness * 100).rounded())
      for device in targets where device.isReady && hardwareEffectDevices.contains(device.id) {
        if let frame = LEDCommand.hardwareBrightness(percent, family: device.family) {
          bluetooth.stream(frame, to: device)
        }
      }
      if effect.isStatic {
        for device in targets { output(effect.palette[0], to: device) }
      }
    } else {
      for device in targets { sendStatic(to: device) }
    }
  }

  func togglePower() {
    setPower(!isOn)
  }

  func setPower(_ on: Bool) {
    isOn = on
    hasInteracted = true
    for device in targets { setPower(on, for: device) }
    updateEffectLoop()
    persist()
  }

  func setPower(_ on: Bool, for device: LightDevice) {
    device.isOn = on
    if device.isReady {
      device.needsPowerOn = false
      bluetooth.enqueue(LEDCommand.power(on, family: device.family), to: device)
    }
    if on {
      apply(to: device)
    }
  }

  // MARK: Effects

  func startEffect(_ effect: Effect) {
    hasInteracted = true
    if activeEffect?.isMusic == true, !effect.isMusic { audio.stop() }
    activeEffectID = effect.id
    clockBase = 0
    clockAnchor = Date.now.timeIntervalSinceReferenceDate
    hardwareEffectDevices.removeAll()
    if !isOn {
      isOn = true
      for device in targets { setPower(true, for: device) }
    } else {
      for device in targets { startEffect(effect, on: device) }
    }
    if effect.isMusic {
      Task { await audio.start() }
    }
    updateEffectLoop()
    persist()
  }

  func stopEffect(restoreColor: Bool = true) {
    guard activeEffectID != nil else { return }
    activeEffectID = nil
    audio.stop()
    for id in hardwareEffectDevices {
      device(id)?.needsBrightnessReset = true
    }
    hardwareEffectDevices.removeAll()
    updateEffectLoop()
    if restoreColor, isOn {
      for device in targets { sendStatic(to: device) }
    }
  }

  func setEffectSpeed(_ speed: Double) {
    let now = Date.now.timeIntervalSinceReferenceDate
    clockBase = effectTime(at: now)
    clockAnchor = now
    effectSpeed = min(max(speed, 0), 1)
    // Built-in effects take a new speed by restarting; wait until the slider settles.
    speedTask?.cancel()
    speedTask = Task { @MainActor [weak self] in
      try? await Task.sleep(for: .milliseconds(150))
      guard !Task.isCancelled, let self, let effect = self.activeEffect, let classic = effect.classic else { return }
      for device in self.targets where device.isReady && self.hardwareEffectDevices.contains(device.id) {
        if let frames = LEDCommand.effect(classic, speed: self.effectSpeed, family: device.family) {
          self.bluetooth.enqueue(frames, to: device)
        }
      }
    }
  }

  /// Seconds of effect time elapsed at `now`, accounting for speed changes along the way.
  func effectTime(at now: TimeInterval) -> Double {
    clockBase + (now - clockAnchor) * timeScale
  }

  private var timeScale: Double {
    guard let effect = activeEffect, effect.usesSpeed else { return 1 }
    return pow(2, (effectSpeed - 0.5) * 4)
  }

  private func startEffect(_ effect: Effect, on device: LightDevice) {
    guard device.isReady, device.isOn else { return }
    // Classic effects run on the controller itself when it has them, so they continue after the app closes.
    if let classic = effect.classic,
      let frames = LEDCommand.effect(classic, speed: effectSpeed, family: device.family)
    {
      ensurePowered(device)
      if let dimmer = LEDCommand.hardwareBrightness(Int((brightness * 100).rounded()), family: device.family) {
        bluetooth.enqueue([dimmer], to: device)
      }
      bluetooth.enqueue(frames, to: device)
      hardwareEffectDevices.insert(device.id)
      device.needsBrightnessReset = true
      device.displayColor = effect.swatches.first ?? .white
    } else {
      hardwareEffectDevices.remove(device.id)
      if effect.isStatic { output(effect.palette[0], to: device) }
    }
  }

  private func updateEffectLoop() {
    let needsLoop = isOn && (activeEffect.map { !$0.isStatic } ?? false)
      && targets.contains { $0.isReady && !hardwareEffectDevices.contains($0.id) }
    if needsLoop {
      if effectTask == nil {
        effectTask = Task { @MainActor [weak self] in
          while !Task.isCancelled {
            self?.tick()
            try? await Task.sleep(nanoseconds: 33_000_000)
          }
        }
      }
    } else {
      effectTask?.cancel()
      effectTask = nil
    }
    // Effects played from this iPhone pause when the screen locks, so keep it awake while they run.
    UIApplication.shared.isIdleTimerDisabled = needsLoop
  }

  private func tick() {
    guard let effect = activeEffect else { return }
    let now = Date.now.timeIntervalSinceReferenceDate
    let frame = effect.isMusic ? audio.frame() : nil
    let color = effect.color(at: effectTime(at: now), audio: frame)
    tickCount &+= 1
    let refreshesInterface = tickCount % 4 == 0
    for device in targets where device.isReady && device.isOn
      && !hardwareEffectDevices.contains(device.id) && !identifying.contains(device.id)
    {
      output(color, to: device, refreshesInterface: refreshesInterface)
    }
  }

  // MARK: Devices

  func setIncluded(_ device: LightDevice, _ included: Bool) {
    device.isIncluded = included
    bluetooth.save()
    if included {
      hasInteracted = true
      apply(to: device)
    } else {
      hardwareEffectDevices.remove(device.id)
    }
    updateEffectLoop()
  }

  /// Makes `device` the only strip that follows the main controls.
  func controlOnly(_ device: LightDevice) {
    for other in devices where other.id != device.id && other.isIncluded {
      other.isIncluded = false
      hardwareEffectDevices.remove(other.id)
    }
    setIncluded(device, true)
  }

  func add(_ found: NearbyDevice) {
    hasInteracted = true
    bluetooth.add(found)
  }

  func forget(_ device: LightDevice) {
    hardwareEffectDevices.remove(device.id)
    bluetooth.forget(device)
    updateEffectLoop()
  }

  func rename(_ device: LightDevice, to name: String) {
    device.customName = name
    bluetooth.save()
  }

  func setColorOrder(_ order: ColorOrder, for device: LightDevice) {
    device.colorOrder = order
    bluetooth.save()
  }

  func setFamilyOverride(_ family: ControllerFamily?, for device: LightDevice) {
    device.familyOverride = family
    bluetooth.save()
  }

  /// Flashes a strip so it's easy to tell which one it is.
  func identify(_ device: LightDevice) {
    guard device.isReady, !identifying.contains(device.id) else { return }
    identifying.insert(device.id)
    let wasOn = device.isOn
    if !wasOn { bluetooth.enqueue(LEDCommand.power(true, family: device.family), to: device) }
    Task { @MainActor [weak self] in
      for step in 0..<6 {
        self?.output(step.isMultiple(of: 2) ? .white : .off, to: device, brightness: 1)
        try? await Task.sleep(for: .milliseconds(300))
      }
      guard let self else { return }
      self.identifying.remove(device.id)
      if !wasOn {
        self.bluetooth.enqueue(LEDCommand.power(false, family: device.family), to: device)
      } else {
        self.restore(device)
      }
    }
  }

  /// Shows a pure color on one strip so its color order can be checked.
  func showTestColor(_ color: RGB, on device: LightDevice) {
    guard device.isReady else { return }
    identifying.insert(device.id)
    output(color, to: device, brightness: 1)
  }

  func endColorTest(on device: LightDevice) {
    guard identifying.remove(device.id) != nil else { return }
    restore(device)
  }

  /// The microphone stops while the app is in the background, so music effects restart it on return.
  func resumeAfterBackground() {
    guard activeEffect?.isMusic == true else { return }
    audio.stop()
    Task { await audio.start() }
  }

  private func deviceBecameReady(_ device: LightDevice) {
    // Leave strips alone on launch; once the person is controlling them, bring returning strips in sync.
    guard device.isIncluded, hasInteracted else { return }
    if !isOn {
      device.isOn = false
      bluetooth.enqueue(LEDCommand.power(false, family: device.family), to: device)
      return
    }
    bluetooth.enqueue(LEDCommand.power(true, family: device.family), to: device)
    apply(to: device)
    updateEffectLoop()
  }

  /// Brings one strip in line with the current color or effect.
  private func apply(to device: LightDevice) {
    guard device.isReady, isOn, device.isOn else { return }
    if let effect = activeEffect {
      startEffect(effect, on: device)
      updateEffectLoop()
    } else {
      sendStatic(to: device)
    }
  }

  private func restore(_ device: LightDevice) {
    if device.isIncluded {
      apply(to: device)
    } else {
      output(device.displayColor, to: device, brightness: 1)
    }
  }

  // MARK: Output

  private func sendStatic(to device: LightDevice) {
    guard device.isReady, device.isOn, !identifying.contains(device.id) else { return }
    hardwareEffectDevices.remove(device.id)
    output(staticColor, to: device)
  }

  /// Sends a color to one strip, applying brightness, color correction and the strip's wiring order.
  private func output(_ color: RGB, to device: LightDevice, brightness level: Double? = nil, refreshesInterface: Bool = true) {
    let level = level ?? brightness
    if refreshesInterface { device.displayColor = color }
    ensurePowered(device)
    if device.needsBrightnessReset, device.family.hasHardwareBrightness {
      device.needsBrightnessReset = false
      if let reset = LEDCommand.hardwareBrightness(100, family: device.family) {
        bluetooth.enqueue([reset], to: device)
      }
    }
    let channels = Self.channels(for: color, brightness: level)
    bluetooth.stream(LEDCommand.color(device.colorOrder.arrange(channels), family: device.family), to: device)
  }

  /// Switches a freshly connected controller on before its first color.
  private func ensurePowered(_ device: LightDevice) {
    guard device.needsPowerOn, device.isReady else { return }
    device.needsPowerOn = false
    bluetooth.enqueue(LEDCommand.power(true, family: device.family), to: device)
  }

  /// Converts a screen color to LED duty cycles. Gamma correction makes the strips match the screen,
  /// and squaring brightness makes the slider feel even to the eye.
  static func channels(for color: RGB, brightness: Double) -> (UInt8, UInt8, UInt8) {
    let c = color.clamped
    let level = min(max(brightness, 0), 1)
    let scale = level * level
    var values = [pow(c.r, 2.2) * scale, pow(c.g, 2.2) * scale, pow(c.b, 2.2) * scale]
    // Keep very dim colors from rounding down to off.
    if let peak = values.max(), peak > 0, peak * 255 < 1 {
      values = values.map { $0 / peak / 255 }
    }
    let bytes = values.map { UInt8(min(max(($0 * 255).rounded(), 0), 255)) }
    return (bytes[0], bytes[1], bytes[2])
  }

  // MARK: Persistence

  func persist() {
    let defaults = UserDefaults.standard
    defaults.set(mode.rawValue, forKey: Keys.mode)
    defaults.set(hue, forKey: Keys.hue)
    defaults.set(saturation, forKey: Keys.saturation)
    defaults.set(Double(whitePoint.x), forKey: Keys.whiteX)
    defaults.set(Double(whitePoint.y), forKey: Keys.whiteY)
    defaults.set(brightness, forKey: Keys.brightness)
    defaults.set(isOn, forKey: Keys.isOn)
    defaults.set(effectSpeed, forKey: Keys.speed)
    if let data = try? JSONEncoder().encode(favorites) {
      defaults.set(data, forKey: Keys.favorites)
    }
  }
}
