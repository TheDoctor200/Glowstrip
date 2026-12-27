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
    guard let central, central.state == .poweredOn, !central.isScanning else { return }
    central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    isScanning = true
  }

  func stopScan() {
    wantsScan = false
    central?.stopScan()
    isScanning = false
  }

  func setShowsAllDevices(_ value: Bool) {
    showsAllDevices = value
    UserDefaults.standard.set(value, forKey: Keys.showAll)
    nearby.removeAll()
    // Restart so devices that were skipped are reported again.
    if wantsScan {
      central?.stopScan()
      isScanning = false
      startScan()
    }
  }

  // MARK: - Devices

  @discardableResult
  func add(_ found: NearbyDevice) -> LightDevice {
    if let existing = device(found.id) { return existing }
    let device = LightDevice(id: found.id, name: found.name, detectedFamily: found.family)
    devices.append(device)
    nearby.removeAll { $0.id == found.id }
    save()
    connect(device)
    return device
  }

  func forget(_ device: LightDevice) {
    if let peripheral = links[device.id]?.peripheral ?? peripherals[device.id] {
      central?.cancelPeripheralConnection(peripheral)
    }
    links[device.id] = nil
    devices.removeAll { $0.id == device.id }
    save()
  }

  func connect(_ device: LightDevice) {
    device.autoConnect = true
    device.isUnsupported = false
    guard let central, central.state == .poweredOn else { return }
    let peripheral = peripherals[device.id] ?? central.retrievePeripherals(withIdentifiers: [device.id]).first
    guard let peripheral else {
      device.connection = .searching
      return
    }
    peripherals[device.id] = peripheral
    if links[device.id] == nil { links[device.id] = Link(peripheral: peripheral) }
    peripheral.delegate = proxy
    device.connection = .connecting
    central.connect(peripheral, options: nil)
    // A pending connection never times out, so after a while show that the strip is out of range.
    Task { @MainActor [weak device] in
      try? await Task.sleep(for: .seconds(8))
      if let device, device.connection == .connecting { device.connection = .searching }
    }
  }

  func disconnect(_ device: LightDevice) {
    device.autoConnect = false
    if let peripheral = links[device.id]?.peripheral ?? peripherals[device.id] {
      central?.cancelPeripheralConnection(peripheral)
    }
    device.connection = .disconnected
    save()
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
    guard let write = link.write, link.peripheral.state == .connected, let device = device(id) else { return }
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
    if link.writeType == .withoutResponse, !link.peripheral.canSendWriteWithoutResponse { return }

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
      if wantsScan { startScan() }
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
    for device in devices {
      device.connection = .disconnected
    }
    for link in links.values {
      link.reset()
    }
  }

  fileprivate func didDiscover(_ peripheral: CBPeripheral, advertisement: [String: Any], rssi: Int) {
    let id = peripheral.identifier
    peripherals[id] = peripheral
    let advertisedName = (advertisement[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name ?? ""
    let name = advertisedName.trimmingCharacters(in: .whitespacesAndNewlines)

    if let device = device(id) {
      if rssi < 0 { device.rssi = rssi }
      if device.connection == .searching, device.autoConnect { connect(device) }
      return
    }

    let services = (advertisement[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []
    let manufacturer = advertisement[CBAdvertisementDataManufacturerDataKey] as? Data
    let isLikely = LEDIdentification.isLikelyLED(name: name, services: services, manufacturerData: manufacturer)
    guard isLikely || (showsAllDevices && !name.isEmpty) else { return }

    let entry = NearbyDevice(
      id: id, name: name.isEmpty ? "LED Controller" : name, rssi: rssi < 0 ? rssi : -90,
      family: LEDIdentification.guessFamily(fromName: name), isLikelyLED: isLikely
    )
    if let index = nearby.firstIndex(where: { $0.id == id }) {
      nearby[index] = entry
    } else {
      nearby.append(entry)
    }
    nearby.sort { ($0.isLikelyLED ? 1 : 0, $0.rssi) > ($1.isLikelyLED ? 1 : 0, $1.rssi) }
  }

  fileprivate func didConnect(_ peripheral: CBPeripheral) {
    let id = peripheral.identifier
    guard let device = device(id) else {
      central?.cancelPeripheralConnection(peripheral)
      return
    }
    let link = links[id] ?? Link(peripheral: peripheral)
    links[id] = link
    link.reset()
    device.connection = .connecting
    peripheral.delegate = proxy
    peripheral.discoverServices(nil)
  }

  fileprivate func didFailToConnect(_ peripheral: CBPeripheral) {
    guard let device = device(peripheral.identifier) else { return }
    device.connection = .searching
    Task { @MainActor [weak self, weak device] in
      try? await Task.sleep(for: .seconds(3))
      guard let self, let device, device.autoConnect, device.connection == .searching else { return }
      self.connect(device)
    }
  }

  fileprivate func didDisconnect(_ peripheral: CBPeripheral) {
    let id = peripheral.identifier
    links[id]?.reset()
    guard let device = device(id) else {
      links[id] = nil
      return
    }
    guard device.autoConnect, !device.isUnsupported, central?.state == .poweredOn else {
      device.connection = .disconnected
      return
    }
    // Reconnect automatically whenever the strip comes back into range.
    device.connection = .searching
    central?.connect(peripheral, options: nil)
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
    guard let match = LEDIdentification.match(name: device.advertisedName, characteristics: link.characteristics) else {
      device.isUnsupported = true
      device.connection = .disconnected
      central?.cancelPeripheralConnection(peripheral)
      return
    }
    device.isUnsupported = false
    device.detectedFamily = match.family
    link.write = match.write
    link.writeType = match.write.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
    if let notify = match.notify, !notify.properties.isDisjoint(with: [.notify, .indicate]) {
      peripheral.setNotifyValue(true, for: notify)
    }
    link.readyAt = ProcessInfo.processInfo.systemUptime + device.family.setupDelay
    link.queue = LEDCommand.handshake(family: device.family)
    device.connection = .connected
    device.isOn = true
    device.needsBrightnessReset = true
    device.needsPowerOn = true
    save()
    onDeviceReady?(device)
    schedulePump(id, after: device.family.setupDelay)
  }

  fileprivate func didWrite(_ peripheral: CBPeripheral) {
    guard let link = links[peripheral.identifier] else { return }
    link.isAwaitingAck = false
    schedulePump(peripheral.identifier, after: 0)
  }

  fileprivate func readyToWrite(_ peripheral: CBPeripheral) {
    schedulePump(peripheral.identifier, after: 0)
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

  init(peripheral: CBPeripheral) {
    self.peripheral = peripheral
  }

  func reset() {
    write = nil
    characteristics = []
    pendingServices = 0
    queue = []
    stream = nil
    isAwaitingAck = false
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
    MainActor.assumeIsolated { owner?.didWrite(peripheral) }
  }

  func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
    MainActor.assumeIsolated { owner?.readyToWrite(peripheral) }
  }
}
