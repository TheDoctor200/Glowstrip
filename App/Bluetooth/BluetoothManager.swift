import CoreBluetooth
import Foundation
import Observation

/// Finds, connects to and talks with LED strip controllers, several at a time.
@MainActor
@Observable
final class BluetoothManager {
  enum Availability {
    case unknown, poweredOn, poweredOff, unauthorized, unsupported, resetting
  }

  private(set) var availability: Availability = .unknown
  private(set) var isScanning = false
  /// Whether a manual refresh is checking and restoring connections.
  private(set) var isRefreshing = false
  private(set) var devices: [LightDevice] = []
  private(set) var nearby: [NearbyDevice] = []
  private(set) var showsAllDevices = UserDefaults.standard.bool(forKey: Keys.showAll)

  /// Called when a controller is connected and ready for commands.
  @ObservationIgnored var onDeviceReady: (@MainActor (LightDevice) -> Void)?

  @ObservationIgnored private var central: CBCentralManager?
  private let proxy = DelegateProxy()
  @ObservationIgnored private var links: [UUID: Link] = [:]
  @ObservationIgnored private var peripherals: [UUID: CBPeripheral] = [:]
  @ObservationIgnored private var wantsScan = false
  /// When each nearby controller last advertised, to drop the ones that are gone.
  @ObservationIgnored private var nearbySeen: [UUID: TimeInterval] = [:]
  @ObservationIgnored private var refreshTask: Task<Void, Never>?
  @ObservationIgnored private var supervisor: Task<Void, Never>?
  /// Strips that were just removed and are still getting their last commands.
  @ObservationIgnored private var closing: [UUID: LightDevice] = [:]

  private enum Keys {
    static let devices = "devices.saved"
    static let showAll = "devices.showAll"
  }

  init() {
    loadDevices()
    proxy.owner = self
    central = CBCentralManager(delegate: proxy, queue: nil, options: [CBCentralManagerOptionShowPowerAlertKey: true])
  }

  func device(_ id: UUID) -> LightDevice? {
    devices.first { $0.id == id }
  }

  // MARK: - Scanning

  func startScan() {
    wantsScan = true
    listConnectedControllers()
    updateScan()
  }

  func stopScan() {
    wantsScan = false
    updateScan()
  }

  /// Scans while someone is looking for strips, during a refresh, or while a saved strip can only be
  /// reached through its advertisement, and stops as soon as none of these apply.
  private func updateScan() {
    guard let central, central.state == .poweredOn else {
      isScanning = false
      return
    }
    let isNeeded = wantsScan || isRefreshing || devices.contains { $0.connection == .searching && needsAdvertisement($0) }
    if isNeeded, !central.isScanning {
      // Repeated reports are needed: a controller's name and mesh address can arrive in different ones.
      central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    } else if !isNeeded, central.isScanning {
      central.stopScan()
    }
    isScanning = isNeeded
  }

  private func needsAdvertisement(_ device: LightDevice) -> Bool {
    guard device.autoConnect else { return false }
    return links[device.id] == nil || (device.family == .haoDeng && device.meshAddressBytes == nil)
  }

  /// Controllers don't advertise while something on this iPhone is connected to them, so ask for those.
  private func listConnectedControllers() {
    guard let central, central.state == .poweredOn else { return }
    for peripheral in central.retrieveConnectedPeripherals(withServices: LEDIdentification.services) {
      guard device(peripheral.identifier) == nil else { continue }
      peripherals[peripheral.identifier] = peripheral
      showNearby(peripheral, name: peripheral.name ?? "", rssi: -60, services: [], manufacturer: nil, mesh: nil)
    }
  }

  func setShowsAllDevices(_ value: Bool) {
    showsAllDevices = value
    UserDefaults.standard.set(value, forKey: Keys.showAll)
    nearby.removeAll()
    nearbySeen.removeAll()
    if wantsScan { listConnectedControllers() }
  }

  // MARK: - Refreshing

  /// Checks every connection and restores the ones that dropped, got stuck or were given up on.
  /// Strips the person disconnected stay disconnected.
  func refresh() {
    guard !isRefreshing, let central, central.state == .poweredOn else { return }
    isRefreshing = true
    nearby.removeAll()
    nearbySeen.removeAll()
    let startedAt = ProcessInfo.processInfo.systemUptime
    let targets = devices.filter(\.autoConnect)
    for device in targets {
      if device.isReady, let link = links[device.id], link.peripheral.state == .connected {
        checkConnection(link)
      } else {
        if let peripheral = links[device.id]?.peripheral, peripheral.state != .disconnected {
          central.cancelPeripheralConnection(peripheral)
        }
        links[device.id] = nil
        device.loginAttempt = 0
        connect(device)
      }
    }
    listConnectedControllers()
    updateScan()
    refreshTask = Task { @MainActor [weak self] in
      try? await Task.sleep(for: .seconds(3))
      for device in targets {
        // A strip that looks connected but doesn't answer has lost its connection.
        if let link = self?.links[device.id], device.isReady, link.lastAnswer < startedAt { self?.reconnect(link) }
      }
      for _ in 0..<14 {
        guard !Task.isCancelled, targets.contains(where: { $0.autoConnect && !$0.isReady && !$0.isLocked }) else { break }
        try? await Task.sleep(for: .milliseconds(500))
      }
      self?.isRefreshing = false
      self?.updateScan()
    }
  }

  private func checkConnection(_ link: Link) {
    link.missedChecks += 1
    link.peripheral.readRSSI()
  }

  /// Drops a connection so that it's made again from scratch.
  private func reconnect(_ link: Link) {
    central?.cancelPeripheralConnection(link.peripheral)
  }

  /// Watches over the connections: keeps controllers from hanging up, and notices when one stops answering.
  private func startSupervising() {
    guard supervisor == nil else { return }
    supervisor = Task { @MainActor [weak self] in
      var tick = 0
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(2))
        guard let self else { return }
        tick += 1
        self.supervise(checksConnections: tick.isMultiple(of: 4))
      }
    }
  }

  private func supervise(checksConnections: Bool) {
    for device in devices where device.isReady {
      guard let link = links[device.id], link.peripheral.state == .connected else { continue }
      if let frame = LEDCommand.keepAlive(family: device.family), link.queue.isEmpty { enqueue([frame], to: device) }
      guard checksConnections else { continue }
      if link.missedChecks >= 3 {
        reconnect(link)
      } else {
        checkConnection(link)
      }
    }
    if wantsScan {
      if checksConnections { listConnectedControllers() }
      let now = ProcessInfo.processInfo.systemUptime
      nearby.removeAll { now - (nearbySeen[$0.id] ?? 0) > 20 }
    }
  }

  // MARK: - Devices

  @discardableResult
  func add(_ found: NearbyDevice) -> LightDevice {
    if let existing = device(found.id) { return existing }
    let device = LightDevice(id: found.id, name: found.name, detectedFamily: found.family)
    if let mesh = found.mesh {
      device.meshAddressBytes = mesh.addressBytes
      device.meshAddress = mesh.meshAddress ?? 0
    }
    devices.append(device)
    nearby.removeAll { $0.id == found.id }
    save()
    connect(device)
    return device
  }

  /// Puts the strips in a new order.
  func arrange(_ order: [UUID]) {
    let places = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
    devices = devices.enumerated()
      .sorted { (places[$0.element.id] ?? .max, $0.offset) < (places[$1.element.id] ?? .max, $1.offset) }
      .map(\.element)
    save()
  }

  func forget(_ device: LightDevice) {
    let id = device.id
    let link = links[id]
    closing[id] = device
    devices.removeAll { $0.id == id }
    save()
    updateScan()
    Task { @MainActor [weak self] in
      await Self.drain(link)
      guard let self else { return }
      self.closing[id] = nil
      // It may have been added again in the meantime.
      guard self.device(id) == nil else { return }
      if let peripheral = link?.peripheral ?? self.peripherals[id] {
        self.central?.cancelPeripheralConnection(peripheral)
      }
      self.links[id] = nil
    }
  }

  /// Lets the last commands out before disconnecting, such as switching the strip off.
  private static func drain(_ link: Link?) async {
    for _ in 0..<12 where link?.write != nil && link?.queue.isEmpty == false {
      try? await Task.sleep(for: .milliseconds(50))
    }
    // The last one still has to be sent over the air.
    if link?.write != nil { try? await Task.sleep(for: .milliseconds(100)) }
  }

  /// Waits until some strips have received everything that was sent to them.
  func flush(_ devices: [LightDevice]) async {
    let pending = devices.filter(\.isReady).compactMap { links[$0.id] }
    for _ in 0..<40 where pending.contains(where: { $0.write != nil && (!$0.queue.isEmpty || $0.stream != nil) }) {
      try? await Task.sleep(for: .milliseconds(50))
    }
    // The last one still has to be sent over the air.
    try? await Task.sleep(for: .milliseconds(150))
  }

  func connect(_ device: LightDevice) {
    device.autoConnect = true
    device.isUnsupported = false
    device.isLocked = false
    defer { updateScan() }
    guard let central, central.state == .poweredOn else { return }
    if device.family == .haoDeng, device.meshAddressBytes == nil {
      // Its commands are encrypted with the address it broadcasts, so find that first.
      device.connection = .searching
      return
    }
    let peripheral = peripherals[device.id] ?? central.retrievePeripherals(withIdentifiers: [device.id]).first
    guard let peripheral else {
      device.connection = .searching
      return
    }
    peripherals[device.id] = peripheral
    let link = links[device.id] ?? Link(peripheral: peripheral)
    links[device.id] = link
    peripheral.delegate = proxy
    device.connection = .connecting
    central.connect(peripheral, options: nil)
    // A pending connection never times out, so after a while show that the strip is out of range.
    Task { @MainActor [weak self, weak device] in
      try? await Task.sleep(for: .seconds(8))
      guard let self, let device, device.connection == .connecting, peripheral.state != .connected else { return }
      device.connection = .searching
      self.updateScan()
    }
  }

  func disconnect(_ device: LightDevice) {
    device.autoConnect = false
    device.connection = .disconnected
    save()
    updateScan()
    guard let peripheral = links[device.id]?.peripheral ?? peripherals[device.id] else { return }
    let link = links[device.id]
    Task { @MainActor [weak self, weak device] in
      await Self.drain(link)
      guard let self, device?.autoConnect != true else { return }
      self.central?.cancelPeripheralConnection(peripheral)
    }
  }

  func save() {
    let saved = devices.map(\.saved)
    if let data = try? JSONEncoder().encode(saved) {
      UserDefaults.standard.set(data, forKey: Keys.devices)
    }
  }

  private func loadDevices() {
    guard let data = UserDefaults.standard.data(forKey: Keys.devices),
      let saved = try? JSONDecoder().decode([LightDevice.Saved].self, from: data)
    else { return }
    let realStrips = saved.filter { $0.isDemo != true }
    devices = realStrips.map(LightDevice.init(saved:))
    if realStrips.count != saved.count { save() }
  }

  private func connectSavedDevices() {
    for device in devices where device.autoConnect && device.connection != .connected {
      connect(device)
    }
  }

  /// Updates a Hao Deng login and tries connecting with it.
  func updateMeshLogin(_ device: LightDevice, name: String?, password: String?) {
    device.meshName = name?.trimmingCharacters(in: .whitespaces)
    device.meshPassword = password
    device.loginAttempt = 0
    save()
    if let peripheral = links[device.id]?.peripheral, peripheral.state != .disconnected {
      central?.cancelPeripheralConnection(peripheral)
    }
    connect(device)
  }

  /// Uses a different command set from now on, reconnecting to find where its commands go.
  func setFamilyOverride(_ family: ControllerFamily?, for device: LightDevice) {
    device.familyOverride = family
    save()
    guard device.autoConnect || device.isUnsupported else { return }
    if let link = links[device.id], link.peripheral.state != .disconnected {
      device.autoConnect = true
      device.isUnsupported = false
      reconnect(link)
    } else {
      connect(device)
    }
  }

  private func beginMeshLogin(_ device: LightDevice, link: Link) {
    guard let pair = link.pair else { return }
    var random = [UInt8](repeating: 0, count: 8)
    for index in random.indices { random[index] = UInt8.random(in: 0...255) }
    let login = device.logins[min(device.loginAttempt, device.logins.count - 1)]
    link.loginRandom = random
    link.loginName = login.name
    link.loginPassword = login.password
    link.loginReads = 0
    let packet = TelinkMesh.pairPacket(name: link.loginName, password: link.loginPassword, random: random)
    link.peripheral.writeValue(packet, for: pair, type: .withResponse)
  }

  private func finishMeshLogin(_ device: LightDevice, link: Link, reply: [UInt8]) {
    if let key = TelinkMesh.sessionKey(name: link.loginName, password: link.loginPassword, random: link.loginRandom, reply: reply) {
      link.sessionKey = key
      device.loginAttempt = 0
      openMeshStatus(device, link: link)
      markReady(device, link: link)
    } else if reply.first == TelinkMesh.loginRejected {
      if device.loginAttempt + 1 < device.logins.count {
        // Try the next login on a fresh connection; controllers may hang up after a wrong one.
        device.loginAttempt += 1
      } else {
        // Don't keep retrying until the person changes the login or resets the controller.
        device.isLocked = true
        device.loginAttempt = 0
        device.connection = .disconnected
      }
      reconnect(link)
    } else if link.loginReads < 4 {
      // The reply isn't there yet.
      readMeshReply(link)
    } else {
      reconnect(link)
    }
  }

  private func readMeshReply(_ link: Link) {
    link.loginReads += 1
    let random = link.loginRandom
    Task { @MainActor [weak link] in
      try? await Task.sleep(for: .milliseconds(300))
      guard let link, let pair = link.pair, link.sessionKey == nil, link.loginRandom == random else { return }
      link.peripheral.readValue(for: pair)
    }
  }

  /// Tells the controller that the login is complete by asking for its status, as its own app does.
  private func openMeshStatus(_ device: LightDevice, link: Link) {
    guard let status = link.status, let key = link.sessionKey, let address = device.meshAddressBytes,
      let packet = TelinkMesh.commandPacket(Data([0x01]), sessionKey: key, address: address, destination: TelinkMesh.meshID)
    else { return }
    link.peripheral.writeValue(packet, for: status, type: .withResponse)
    link.peripheral.setNotifyValue(true, for: status)
  }

  // MARK: - Sending

  /// Queues commands that must all arrive, in order, such as power or effect changes.
  func enqueue(_ frames: [Data], to device: LightDevice) {
    guard !frames.isEmpty, let link = links[device.id], link.write != nil else { return }
    link.queue.append(contentsOf: frames)
    if link.queue.count > 32 { link.queue.removeFirst(link.queue.count - 32) }
    schedulePump(device.id, after: 0)
  }

  /// Sends a continuously changing value, such as a color while dragging. Only the newest is kept.
  func stream(_ frame: Data, to device: LightDevice) {
    guard let link = links[device.id], link.write != nil else { return }
    link.stream = frame
    schedulePump(device.id, after: 0)
  }

  private func schedulePump(_ id: UUID, after delay: TimeInterval) {
    guard let link = links[id], !link.isScheduled else { return }
    link.isScheduled = true
    Task { @MainActor [weak self] in
      if delay > 0 {
        try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
      }
      self?.pump(id)
    }
  }

  private func pump(_ id: UUID) {
    guard let link = links[id] else { return }
    link.isScheduled = false
    guard let write = link.write, link.peripheral.state == .connected, let device = device(id) ?? closing[id] else { return }
    guard !link.queue.isEmpty || link.stream != nil else { return }

    let now = ProcessInfo.processInfo.systemUptime
    let family = device.family
    let earliest = max(link.readyAt, link.lastWrite + family.minimumWriteInterval)
    if now < earliest {
      schedulePump(id, after: earliest - now)
      return
    }
    if link.isAwaitingAck, now - link.lastWrite < 0.4 {
      schedulePump(id, after: 0.02)
      return
    }
    // Resumes from peripheralIsReady(toSendWriteWithoutResponse:).
    if link.writeType == .withoutResponse, !link.peripheral.canSendWriteWithoutResponse {
      // Look again later in case that call never comes.
      schedulePump(id, after: 0.5)
      return
    }

    var frame: Data
    if !link.queue.isEmpty {
      frame = link.queue.removeFirst()
    } else if let stream = link.stream {
      frame = stream
      link.stream = nil
    } else {
      return
    }
    if family == .zengge {
      frame = LEDCommand.zenggeWrap(frame, sequence: link.sequence)
      link.sequence &+= 1
    } else if family == .haoDeng {
      guard let key = link.sessionKey, let address = device.meshAddressBytes,
        let packet = TelinkMesh.commandPacket(frame, sessionKey: key, address: address, destination: device.meshAddress)
      else { return }
      frame = packet
    }
    link.peripheral.writeValue(frame, for: write, type: link.writeType)
    link.lastWrite = now
    link.isAwaitingAck = link.writeType == .withResponse
    if !link.queue.isEmpty || link.stream != nil {
      schedulePump(id, after: family.minimumWriteInterval)
    }
  }

  // MARK: - Central events

  fileprivate func centralDidUpdateState(_ central: CBCentralManager) {
    switch central.state {
    case .poweredOn:
      availability = .poweredOn
      connectSavedDevices()
      if wantsScan { listConnectedControllers() }
      updateScan()
      startSupervising()
    case .poweredOff:
      availability = .poweredOff
      markAllDisconnected()
    case .unauthorized:
      availability = .unauthorized
      markAllDisconnected()
    case .unsupported:
      availability = .unsupported
    case .resetting:
      availability = .resetting
      markAllDisconnected()
    default:
      availability = .unknown
    }
  }

  private func markAllDisconnected() {
    isScanning = false
    isRefreshing = false
    refreshTask?.cancel()
    nearby.removeAll()
    nearbySeen.removeAll()
    for device in devices {
      device.connection = .disconnected
    }
    // Peripherals don't survive Bluetooth being switched off, so look them up again afterwards.
    links.removeAll()
    peripherals.removeAll()
  }

  fileprivate func didDiscover(_ peripheral: CBPeripheral, advertisement: [String: Any], rssi: Int) {
    let id = peripheral.identifier
    peripherals[id] = peripheral
    let localName = (advertisement[CBAdvertisementDataLocalNameKey] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
    let name = localName ?? peripheral.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let manufacturer = advertisement[CBAdvertisementDataManufacturerDataKey] as? Data
    let mesh = TelinkMesh.advertisement(from: manufacturer)

    if let device = device(id) {
      updateSaved(device, localName: localName, manufacturer: manufacturer, mesh: mesh, rssi: rssi)
      return
    }
    let services = (advertisement[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []
    showNearby(peripheral, name: name, rssi: rssi, services: services, manufacturer: manufacturer, mesh: mesh)
  }

  /// Takes in what a strip that's already been added is advertising.
  private func updateSaved(
    _ device: LightDevice, localName: String?, manufacturer: Data?, mesh: TelinkMesh.Advertisement?, rssi: Int
  ) {
    if rssi < 0, device.rssi.map({ abs($0 - rssi) > 3 }) ?? true { device.rssi = rssi }
    var hasChanged = false
    if let mesh {
      if device.meshAddressBytes != mesh.address {
        device.meshAddressBytes = mesh.address
        hasChanged = true
      }
      if let meshAddress = mesh.meshAddress, device.meshAddress != meshAddress {
        device.meshAddress = meshAddress
        hasChanged = true
      }
      if device.detectedFamily != .haoDeng {
        device.detectedFamily = .haoDeng
        hasChanged = true
      }
      // A mesh controller's name changes when it's reset or added to the Hao Deng app, and so does its login.
      if let localName, !localName.isEmpty, device.advertisedName != localName {
        device.advertisedName = localName
        device.loginAttempt = 0
        hasChanged = true
        if device.isLocked, device.autoConnect { device.connection = .searching }
      }
    }
    if hasChanged { save() }
    if device.connection == .searching, device.autoConnect, links[device.id]?.peripheral.state != .connecting { connect(device) }
  }

  private func showNearby(
    _ peripheral: CBPeripheral, name: String, rssi: Int, services: [CBUUID], manufacturer: Data?, mesh: TelinkMesh.Advertisement?
  ) {
    let id = peripheral.identifier
    let isLikely = LEDIdentification.isLikelyLED(name: name, services: services, manufacturerData: manufacturer)
    let index = nearby.firstIndex { $0.id == id }
    guard index != nil || isLikely || (showsAllDevices && !name.isEmpty) else { return }
    let lastSeen = nearbySeen[id] ?? 0
    let now = ProcessInfo.processInfo.systemUptime

    var entry = NearbyDevice(
      id: id, name: name, rssi: rssi < 0 ? rssi : -90,
      family: LEDIdentification.guessFamily(fromName: name, manufacturerData: manufacturer), isLikelyLED: isLikely,
      mesh: mesh.map { NearbyDevice.MeshInfo(addressBytes: $0.address, meshAddress: $0.meshAddress) }
    )
    guard let index else {
      nearbySeen[id] = now
      nearby.append(entry)
      sortNearby()
      return
    }
    // One report can lack what another one had, so add them up.
    let known = nearby[index]
    if entry.name.isEmpty { entry.name = known.name }
    entry.family = entry.family ?? known.family
    entry.isLikelyLED = entry.isLikelyLED || known.isLikelyLED
    if let mesh = known.mesh {
      entry.mesh = NearbyDevice.MeshInfo(
        addressBytes: entry.mesh?.addressBytes ?? mesh.addressBytes, meshAddress: entry.mesh?.meshAddress ?? mesh.meshAddress
      )
    }
    var steady = entry
    steady.rssi = known.rssi
    // Reports arrive many times a second; signal strength alone doesn't need to update that often.
    guard steady != known || now - lastSeen > 2 else { return }
    nearbySeen[id] = now
    nearby[index] = entry
    if steady != known { sortNearby() }
  }

  private func sortNearby() {
    nearby.sort { ($0.isLikelyLED ? 1 : 0, $0.rssi) > ($1.isLikelyLED ? 1 : 0, $1.rssi) }
  }

  fileprivate func didConnect(_ peripheral: CBPeripheral) {
    let id = peripheral.identifier
    guard let device = device(id) else {
      central?.cancelPeripheralConnection(peripheral)
      return
    }
    guard device.autoConnect else {
      central?.cancelPeripheralConnection(peripheral)
      return
    }
    let link = links[id] ?? Link(peripheral: peripheral)
    links[id] = link
    link.reset()
    device.connection = .connecting
    peripheral.delegate = proxy
    peripheral.discoverServices(nil)
    // Setting up takes a second or two. If it stalls, start over instead of waiting forever.
    let setup = link.setup
    Task { @MainActor [weak self, weak link] in
      try? await Task.sleep(for: .seconds(10))
      guard let self, let link, link.setup == setup, !link.isReady, peripheral.state == .connected else { return }
      self.reconnect(link)
    }
  }

  fileprivate func didFailToConnect(_ peripheral: CBPeripheral) {
    guard let device = device(peripheral.identifier) else { return }
    retry(device)
  }

  fileprivate func didDisconnect(_ peripheral: CBPeripheral) {
    let id = peripheral.identifier
    // A refresh may already have replaced this connection.
    if let link = links[id], link.peripheral === peripheral {
      if link.isReady { link.failures = 0 }
      link.reset()
    }
    guard let device = device(id) else {
      links[id] = nil
      return
    }
    guard device.autoConnect, !device.isUnsupported, !device.isLocked, central?.state == .poweredOn else {
      device.connection = .disconnected
      return
    }
    retry(device)
  }

  /// Reconnects whenever the strip comes back into range. The first try is immediate; if connecting
  /// keeps failing, the pauses get longer.
  private func retry(_ device: LightDevice) {
    device.connection = .searching
    updateScan()
    let failures = links[device.id]?.failures ?? 0
    links[device.id]?.failures += 1
    guard failures > 0 else {
      connect(device)
      return
    }
    Task { @MainActor [weak self, weak device] in
      try? await Task.sleep(for: .seconds(min(pow(2, Double(failures - 1)), 15)))
      guard let self, let device, device.autoConnect, device.connection == .searching, !device.isLocked else { return }
      self.connect(device)
    }
  }

  // MARK: - Peripheral events

  fileprivate func didDiscoverServices(_ peripheral: CBPeripheral) {
    guard let link = links[peripheral.identifier] else { return }
    let services = peripheral.services ?? []
    link.pendingServices = services.count
    link.characteristics = []
    if services.isEmpty { finishSetup(peripheral) }
    for service in services {
      peripheral.discoverCharacteristics(nil, for: service)
    }
  }

  fileprivate func didDiscoverCharacteristics(_ peripheral: CBPeripheral, service: CBService) {
    guard let link = links[peripheral.identifier] else { return }
    link.characteristics.append(contentsOf: service.characteristics ?? [])
    link.pendingServices -= 1
    if link.pendingServices <= 0 { finishSetup(peripheral) }
  }

  private func finishSetup(_ peripheral: CBPeripheral) {
    let id = peripheral.identifier
    guard let device = device(id), let link = links[id], link.write == nil else { return }
    guard
      let match = LEDIdentification.match(
        name: device.advertisedName, hint: device.detectedFamily, forced: device.familyOverride,
        characteristics: link.characteristics)
    else {
      // Discovery can come back empty when the connection drops halfway.
      if link.characteristics.isEmpty {
        reconnect(link)
        return
      }
      device.isUnsupported = true
      device.connection = .disconnected
      central?.cancelPeripheralConnection(peripheral)
      return
    }
    device.isUnsupported = false
    if device.familyOverride == nil { device.detectedFamily = match.family }
    link.write = match.write
    link.writeType = match.write.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
    // Mesh controllers can silently drop commands that don't ask for a confirmation.
    if match.pair != nil, match.write.properties.contains(.write) { link.writeType = .withResponse }
    if match.pair == nil, let notify = match.notify, !notify.properties.isDisjoint(with: [.notify, .indicate]) {
      peripheral.setNotifyValue(true, for: notify)
    }
    if let pair = match.pair {
      guard device.meshAddressBytes != nil else {
        // Disconnect until its advertisement shows the address that encrypts its commands.
        device.detectedFamily = .haoDeng
        reconnect(link)
        return
      }
      link.pair = pair
      link.status = match.notify
      beginMeshLogin(device, link: link)
      return
    }
    markReady(device, link: link)
  }

  private func markReady(_ device: LightDevice, link: Link) {
    link.readyAt = ProcessInfo.processInfo.systemUptime + device.family.setupDelay
    link.queue = LEDCommand.handshake(family: device.family)
    link.isReady = true
    link.missedChecks = 0
    link.lastAnswer = ProcessInfo.processInfo.systemUptime
    device.connection = .connected
    device.isLocked = false
    device.needsBrightnessReset = true
    device.needsPowerOn = true
    save()
    updateScan()
    onDeviceReady?(device)
    schedulePump(device.id, after: device.family.setupDelay)
  }

  fileprivate func didWrite(_ peripheral: CBPeripheral, characteristic: CBCharacteristic, failed: Bool) {
    guard let link = links[peripheral.identifier] else { return }
    if characteristic.uuid == TelinkMesh.pairCharacteristic {
      if failed {
        reconnect(link)
      } else if link.sessionKey == nil {
        // The controller needs a moment before its reply can be read.
        readMeshReply(link)
      }
      return
    }
    guard characteristic.uuid == link.write?.uuid else { return }
    link.isAwaitingAck = false
    link.writeFailures = failed ? link.writeFailures + 1 : 0
    if link.writeFailures >= 3 {
      reconnect(link)
      return
    }
    schedulePump(peripheral.identifier, after: 0)
  }

  fileprivate func didReadRSSI(_ peripheral: CBPeripheral, rssi: Int?) {
    guard let link = links[peripheral.identifier], let rssi else { return }
    link.missedChecks = 0
    link.lastAnswer = ProcessInfo.processInfo.systemUptime
    if rssi < 0, let device = device(peripheral.identifier) { device.rssi = rssi }
  }

  fileprivate func didRead(_ peripheral: CBPeripheral, characteristic: CBCharacteristic) {
    guard characteristic.uuid == TelinkMesh.pairCharacteristic, let link = links[peripheral.identifier],
      link.sessionKey == nil, let device = device(peripheral.identifier)
    else { return }
    finishMeshLogin(device, link: link, reply: characteristic.value.map(Array.init) ?? [])
  }

  fileprivate func readyToWrite(_ peripheral: CBPeripheral) {
    // Right away, rather than waiting for the check that's already scheduled.
    pump(peripheral.identifier)
  }
}

/// The connection to one controller and its outgoing commands.
private final class Link {
  let peripheral: CBPeripheral
  var write: CBCharacteristic?
  var writeType: CBCharacteristicWriteType = .withoutResponse
  var characteristics: [CBCharacteristic] = []
  var pendingServices = 0
  var queue: [Data] = []
  var stream: Data?
  var lastWrite: TimeInterval = 0
  var readyAt: TimeInterval = 0
  var isScheduled = false
  var isAwaitingAck = false
  var sequence: UInt8 = 0
  /// Tells one connection attempt from the next.
  var setup = 0
  var isReady = false
  /// Connections in a row that ended before the controller was ready.
  var failures = 0
  var writeFailures = 0
  /// Signal checks the controller hasn't answered.
  var missedChecks = 0
  var lastAnswer: TimeInterval = 0
  // Hao Deng mesh login
  var pair: CBCharacteristic?
  var status: CBCharacteristic?
  var loginReads = 0
  var loginRandom: [UInt8] = []
  var loginName = ""
  var loginPassword = ""
  var sessionKey: [UInt8]?

  init(peripheral: CBPeripheral) {
    self.peripheral = peripheral
  }

  func reset() {
    setup += 1
    isReady = false
    writeFailures = 0
    missedChecks = 0
    write = nil
    characteristics = []
    pendingServices = 0
    queue = []
    stream = nil
    isAwaitingAck = false
    pair = nil
    status = nil
    loginRandom = []
    sessionKey = nil
  }
}

/// Receives CoreBluetooth callbacks, which arrive on the main queue, and hands them to the manager.
private final class DelegateProxy: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
  weak var owner: BluetoothManager?

  func centralManagerDidUpdateState(_ central: CBCentralManager) {
    MainActor.assumeIsolated { owner?.centralDidUpdateState(central) }
  }

  func centralManager(
    _ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
    advertisementData: [String: Any], rssi RSSI: NSNumber
  ) {
    MainActor.assumeIsolated {
      owner?.didDiscover(peripheral, advertisement: advertisementData, rssi: RSSI.intValue)
    }
  }

  func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
    MainActor.assumeIsolated { owner?.didConnect(peripheral) }
  }

  func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
    MainActor.assumeIsolated { owner?.didFailToConnect(peripheral) }
  }

  func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
    MainActor.assumeIsolated { owner?.didDisconnect(peripheral) }
  }

  func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
    MainActor.assumeIsolated { owner?.didDiscoverServices(peripheral) }
  }

  func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
    MainActor.assumeIsolated { owner?.didDiscoverCharacteristics(peripheral, service: service) }
  }

  func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
    let failed = error != nil
    MainActor.assumeIsolated { owner?.didWrite(peripheral, characteristic: characteristic, failed: failed) }
  }

  func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
    MainActor.assumeIsolated { owner?.didRead(peripheral, characteristic: characteristic) }
  }

  func peripheral(_ peripheral: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
    let rssi = error == nil ? RSSI.intValue : nil
    MainActor.assumeIsolated { owner?.didReadRSSI(peripheral, rssi: rssi) }
  }

  func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
    MainActor.assumeIsolated { owner?.readyToWrite(peripheral) }
  }
}
