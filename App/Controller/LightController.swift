import SwiftUI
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
  /// The one the app, its shortcuts and the Dynamic Island use.
  static let shared = LightController()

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

  // Sound sync
  enum SoundSource {
    /// Songs played by Glowstrip's music player.
    case music
    /// The device's microphone, and controllers' own microphones.
    case microphone
  }

  /// Where sound-reactive effects get their sound.
  private(set) var soundSource = SoundSource.microphone
  private(set) var musicStyle = MusicStyle.pulse
  private(set) var micStyle = MusicStyle.pulse
  /// Whether playing a song makes the lights follow it.
  private(set) var syncsMusic = true
  /// Whether strips with a built-in microphone use it, instead of following the device's.
  private(set) var usesControllerMic = true
  private(set) var micSensitivity = 0.6

  let bluetooth: BluetoothManager
  let audio = AudioMonitor()
  let music = MusicPlayer()
  /// The person's groups of strips, in their order.
  private(set) var groups: [StripGroup] = []
  @ObservationIgnored private(set) lazy var schedule = ScheduleRunner(lights: self)
  #if os(iOS)
  @ObservationIgnored private(set) lazy var island = IslandController(lights: self)
  #else
  /// Keeps the Mac awake and the effect smooth while one is played from it.
  @ObservationIgnored private var streamingActivity: (any NSObjectProtocol)?
  #endif

  @ObservationIgnored private var hasInteracted = false
  @ObservationIgnored private var hardwareEffectDevices: Set<UUID> = []
  /// Strips listening with their own microphone.
  @ObservationIgnored private var controllerMicDevices: Set<UUID> = []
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
    static let groups = "strips.groups"
    static let musicStyle = "sound.musicStyle"
    static let micStyle = "sound.micStyle"
    static let syncsMusic = "sound.syncsMusic"
    static let controllerMic = "sound.controllerMic"
    static let micSensitivity = "sound.micSensitivity"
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
    if let data = defaults.data(forKey: Keys.groups), let saved = try? JSONDecoder().decode([StripGroup].self, from: data) {
      groups = saved
    }
    if let raw = defaults.string(forKey: Keys.musicStyle), let style = MusicStyle(rawValue: raw) { musicStyle = style }
    if let raw = defaults.string(forKey: Keys.micStyle), let style = MusicStyle(rawValue: raw) { micStyle = style }
    if defaults.object(forKey: Keys.syncsMusic) != nil { syncsMusic = defaults.bool(forKey: Keys.syncsMusic) }
    if defaults.object(forKey: Keys.controllerMic) != nil { usesControllerMic = defaults.bool(forKey: Keys.controllerMic) }
    if defaults.object(forKey: Keys.micSensitivity) != nil { micSensitivity = defaults.double(forKey: Keys.micSensitivity) }
    audio.sensitivity = micSensitivity
    bluetooth.onDeviceReady = { [weak self] device in
      self?.deviceBecameReady(device)
    }
    music.onPlay = { [weak self] in
      guard let self, self.syncsMusic else { return }
      if !self.isMusicSyncing { self.startMusicSync() }
    }
    schedule.start()
    #if os(iOS)
    IslandCommand.perform = { [weak self] in await self?.perform($0) }
    #endif
  }

  #if os(iOS)
  /// Carries out a button in the Dynamic Island, even if the app was closed.
  private func perform(_ command: IslandCommand) async {
    switch command {
    case let .power(on):
      setPower(on)
    case let .brightness(change):
      // In even steps, but never all the way down to where the strips look off.
      let percent = Int((brightness * 100).rounded()) + change
      setBrightness(Double(min(max(percent, 5), 100)) / 100)
      persist()
    }
    await island.refresh(fromShortcut: true)
    _ = await deliver(to: targets)
    await island.refresh(fromShortcut: true)
  }
  #endif

  /// Waits until some strips have what was just changed, and returns the ones that got it. Strips that are
  /// still connecting, because the app was closed, get it as soon as they're ready.
  func deliver(to strips: [LightDevice]) async -> [LightDevice] {
    let wanted = strips.filter(\.autoConnect)
    for _ in 0..<48 {
      if [.poweredOff, .unauthorized, .unsupported].contains(bluetooth.availability) { break }
      if wanted.allSatisfy({ $0.isReady || $0.isLocked || $0.isUnsupported }) { break }
      try? await Task.sleep(for: .milliseconds(250))
    }
    let ready = wanted.filter(\.isReady)
    await bluetooth.flush(ready)
    return ready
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
    let audioFrame = effect.isMusic ? soundFrame() : nil
    return effect.color(at: effectTime(at: date.timeIntervalSinceReferenceDate), audio: audioFrame)
  }

  /// The sound that drives sound-reactive effects right now.
  private func soundFrame() -> AudioFrame {
    soundSource == .music ? music.frame() : audio.frame()
  }

  var isMusicSyncing: Bool { activeEffect?.isMusic == true && soundSource == .music }
  var isMicSyncing: Bool { activeEffect?.isMusic == true && soundSource == .microphone }

  /// Whether every strip that follows the controls is listening with its own microphone.
  var isOnlyUsingControllerMics: Bool {
    let ready = targets.filter(\.isReady)
    return !ready.isEmpty && ready.allSatisfy { controllerMicDevices.contains($0.id) }
  }

  /// Whether an effect is streamed from this device rather than run by the controllers.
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

  /// Sends the current color once more.
  func selectAgain() {
    showStaticColor()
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

  /// Switches one strip because its schedule says so. If it isn't connected, that happens once it is.
  /// With `isDone`, the controller already switched by itself and only the app has to catch up.
  func applySchedule(_ on: Bool, to device: LightDevice, isDone: Bool = false) {
    if on, device.isIncluded, !isOn {
      // The main controls were off; they're needed again now that one of their strips is on.
      for other in targets where other.id != device.id { other.isOn = false }
      isOn = true
    }
    if isDone {
      device.isOn = on
      device.scheduledPower = nil
    } else {
      setPower(on, for: device)
      device.scheduledPower = device.isReady ? nil : on
    }
    if device.isIncluded, !targets.contains(where: \.isOn) { isOn = false }
    updateEffectLoop()
    persist()
  }

  /// Switches some strips by themselves, also while the main controls are off.
  func setPower(_ on: Bool, for strips: [LightDevice]) {
    hasInteracted = true
    for device in strips where device.isReady { applySchedule(on, to: device) }
  }

  /// Switches some strips from a shortcut. Ones that aren't connected follow once they are.
  func switchStrips(_ on: Bool, _ strips: [LightDevice]) {
    hasInteracted = true
    for device in strips { applySchedule(on, to: device) }
  }

  func setPower(_ on: Bool, for device: LightDevice) {
    device.isOn = on
    device.scheduledPower = nil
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
    switchOffControllerMics()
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
    updateMicrophone()
    updateEffectLoop()
    persist()
  }

  /// Listens with the device's microphone only while a strip needs it.
  private func updateMicrophone() {
    let needsPhoneMic = isMicSyncing && (targets.isEmpty || targets.contains { !controllerMicDevices.contains($0.id) })
    if needsPhoneMic {
      Task { await audio.start() }
    } else {
      audio.stop()
    }
  }

  private func switchOffControllerMics() {
    for id in controllerMicDevices {
      if let device = device(id), device.isReady, let off = LEDCommand.builtInMic(false, family: device.family) {
        bluetooth.enqueue([off], to: device)
      }
    }
    controllerMicDevices.removeAll()
  }

  // MARK: Music and Mic

  /// Makes the lights follow the songs playing in Glowstrip.
  func startMusicSync() {
    guard let effect = musicStyle.effect else { return }
    soundSource = .music
    startEffect(effect)
  }

  /// Makes the lights follow the sound in the room.
  func startMicSync() {
    guard let effect = micStyle.effect else { return }
    music.pause()
    soundSource = .microphone
    startEffect(effect)
  }

  func setMusicStyle(_ style: MusicStyle) {
    musicStyle = style
    persist()
    if isMusicSyncing { startMusicSync() }
  }

  func setMicStyle(_ style: MusicStyle) {
    micStyle = style
    persist()
    if isMicSyncing { startMicSync() }
  }

  func setSyncsMusic(_ value: Bool) {
    syncsMusic = value
    persist()
    if value, music.isPlaying, !isMusicSyncing {
      startMusicSync()
    } else if !value, isMusicSyncing {
      stopEffect()
    }
  }

  func setUsesControllerMic(_ value: Bool) {
    usesControllerMic = value
    persist()
    if isMicSyncing { startMicSync() }
  }

  func setMicSensitivity(_ value: Double) {
    micSensitivity = min(max(value, 0), 1)
    audio.sensitivity = micSensitivity
    for id in controllerMicDevices {
      if let device = device(id), let frame = LEDCommand.builtInMicSensitivity(Int(micSensitivity * 100), family: device.family) {
        bluetooth.stream(frame, to: device)
      }
    }
  }

  func stopEffect(restoreColor: Bool = true) {
    guard activeEffectID != nil else { return }
    activeEffectID = nil
    audio.stop()
    switchOffControllerMics()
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
    // A strip with its own microphone listens to the room by itself, even with the app closed.
    if effect.isMusic, soundSource == .microphone, usesControllerMic,
      let micOn = LEDCommand.builtInMic(true, family: device.family),
      let sensitivity = LEDCommand.builtInMicSensitivity(Int(micSensitivity * 100), family: device.family)
    {
      ensurePowered(device)
      bluetooth.enqueue([micOn, sensitivity], to: device)
      controllerMicDevices.insert(device.id)
      hardwareEffectDevices.insert(device.id)
      device.displayColor = effect.swatches.first ?? .white
      return
    }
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
      && targets.contains { $0.isReady && $0.isOn && !hardwareEffectDevices.contains($0.id) }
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
    #if os(iOS)
    // Effects played from this iPhone pause when the screen locks, so keep it awake while they run.
    UIApplication.shared.isIdleTimerDisabled = needsLoop
    #else
    if needsLoop, streamingActivity == nil {
      streamingActivity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Playing a light effect")
    } else if !needsLoop, let activity = streamingActivity {
      ProcessInfo.processInfo.endActivity(activity)
      streamingActivity = nil
    }
    #endif
  }

  private func tick() {
    guard let effect = activeEffect else { return }
    let now = Date.now.timeIntervalSinceReferenceDate
    let frame = effect.isMusic ? soundFrame() : nil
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
      release(device)
    }
    updateMicrophone()
    updateEffectLoop()
  }

  /// Makes `strips` the only ones that follow the main controls.
  func controlOnly(_ strips: [LightDevice]) {
    let ids = Set(strips.map(\.id))
    for other in devices where !ids.contains(other.id) && other.isIncluded {
      other.isIncluded = false
      release(other)
    }
    for device in strips { setIncluded(device, true) }
  }

  // MARK: Groups

  func group(of device: LightDevice) -> StripGroup? {
    device.groupID.flatMap { id in groups.first { $0.id == id } }
  }

  /// The strips in a group, or the ones without a group.
  func strips(in group: StripGroup?) -> [LightDevice] {
    devices.filter { self.group(of: $0)?.id == group?.id }
  }

  @discardableResult
  func addGroup(named name: String) -> StripGroup {
    let group = StripGroup(name: name)
    groups.append(group)
    saveGroups()
    return group
  }

  func rename(_ group: StripGroup, to name: String) {
    guard let index = groups.firstIndex(where: { $0.id == group.id }) else { return }
    groups[index].name = name
    saveGroups()
  }

  /// Removes a group. Its strips stay, without a group.
  func delete(_ group: StripGroup) {
    for device in devices where device.groupID == group.id { device.groupID = nil }
    groups.removeAll { $0.id == group.id }
    saveGroups()
    bluetooth.save()
  }

  /// Moves a group up or down by `distance` places.
  func move(_ group: StripGroup, by distance: Int) {
    guard let index = groups.firstIndex(where: { $0.id == group.id }), groups.indices.contains(index + distance) else { return }
    groups.swapAt(index, index + distance)
    saveGroups()
  }

  func setGroup(_ id: UUID?, for device: LightDevice) {
    device.groupID = id
    bluetooth.save()
  }

  /// Applies a new order and grouping of the strips.
  func arrange(_ places: [StripPlace]) {
    for place in places { device(place.strip)?.groupID = place.group }
    bluetooth.arrange(places.map(\.strip))
  }

  private func saveGroups() {
    if let data = try? JSONEncoder().encode(groups) { UserDefaults.standard.set(data, forKey: Keys.groups) }
  }

  /// Stops a strip that no longer follows the controls from running the current effect's hardware modes.
  private func release(_ device: LightDevice) {
    hardwareEffectDevices.remove(device.id)
    if controllerMicDevices.remove(device.id) != nil, device.isReady,
      let off = LEDCommand.builtInMic(false, family: device.family)
    {
      bluetooth.enqueue([off], to: device)
    }
  }

  func add(_ found: NearbyDevice) {
    hasInteracted = true
    bluetooth.add(found)
  }

  func forget(_ device: LightDevice) {
    hardwareEffectDevices.remove(device.id)
    controllerMicDevices.remove(device.id)
    schedule.forget(device)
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
    bluetooth.setFamilyOverride(family, for: device)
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
    #if os(iOS)
    island.appDidOpen()
    #endif
    schedule.runDueEvents()
    for device in devices { schedule.storeTimers(in: device, setsClock: true) }
    guard isMicSyncing else { return }
    audio.stop()
    updateMicrophone()
  }

  private func deviceBecameReady(_ device: LightDevice) {
    schedule.runDueEvents()
    schedule.storeTimers(in: device, setsClock: true)
    if let power = device.scheduledPower {
      setPower(power, for: device)
      updateEffectLoop()
      return
    }
    // A strip that was switched off on its own stays off when it comes back.
    if !device.isOn {
      bluetooth.enqueue(LEDCommand.power(false, family: device.family), to: device)
      return
    }
    // Leave strips alone on launch; once the person is controlling them, bring returning strips in sync.
    guard device.isIncluded, hasInteracted else { return }
    if !isOn {
      device.isOn = false
      bluetooth.enqueue(LEDCommand.power(false, family: device.family), to: device)
      return
    }
    bluetooth.enqueue(LEDCommand.power(true, family: device.family), to: device)
    apply(to: device)
    updateMicrophone()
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
    defaults.set(musicStyle.rawValue, forKey: Keys.musicStyle)
    defaults.set(micStyle.rawValue, forKey: Keys.micStyle)
    defaults.set(syncsMusic, forKey: Keys.syncsMusic)
    defaults.set(usesControllerMic, forKey: Keys.controllerMic)
    defaults.set(micSensitivity, forKey: Keys.micSensitivity)
  }
}
