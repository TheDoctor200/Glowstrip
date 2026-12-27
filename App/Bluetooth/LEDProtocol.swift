import CoreBluetooth
import Foundation

/// The command languages spoken by common Bluetooth LED strip controllers.
enum ControllerFamily: String, Codable, CaseIterable, Identifiable, Sendable {
  case elk, melk, keepsmileClassic, triones, ledble, bjled, keepsmile, zengge, haoDeng

  var id: String { rawValue }

  var title: String {
    switch self {
    case .elk: "ELK-BLEDOM"
    case .melk: "MELK"
    case .keepsmileClassic: "Keepsmile Classic"
    case .triones: "Triones / HappyLighting"
    case .ledble: "LED+LAMP (LEDBLE)"
    case .bjled: "MohuanLED (BJ_LED)"
    case .keepsmile: "Keepsmile"
    case .zengge: "Magic Home (LEDnetWF)"
    case .haoDeng: "Hao Deng Mesh"
    }
  }

  /// The apps these controllers usually come with, to help people recognize theirs.
  var appNames: String {
    switch self {
    case .elk: "duoCo Strip, Lotus Lamp X"
    case .melk: "Magic Lantern"
    case .keepsmileClassic: "Keepsmile, models named KS03- or KS04-"
    case .triones: "HappyLighting, Magic Light"
    case .ledble: "LED+LAMP"
    case .bjled: "MohuanLED"
    case .keepsmile: "Keepsmile"
    case .zengge: "Magic Home, Zengge"
    case .haoDeng: "Hao Deng"
    }
  }

  /// Every family, most common first.
  static let byPopularity: [ControllerFamily] = [
    .elk, .triones, .haoDeng, .zengge, .ledble, .bjled, .keepsmile, .keepsmileClassic, .melk,
  ]

  /// The shortest gap between writes the controller reliably accepts.
  var minimumWriteInterval: TimeInterval {
    switch self {
    case .triones: 0.03
    case .ledble, .zengge: 0.05
    case .haoDeng: 0.06
    default: 0.04
    }
  }

  /// How long to wait after connecting before the first command.
  var setupDelay: TimeInterval {
    switch self {
    case .zengge: 0.5
    case .ledble: 0.3
    case .haoDeng: 0.1
    default: 0.05
    }
  }

  /// Whether Glowstrip knows how to switch on a microphone built into the controller.
  var hasBuiltInMicCommands: Bool {
    self == .elk || self == .melk
  }

  var hasHardwareBrightness: Bool {
    switch self {
    case .elk, .melk, .keepsmileClassic, .ledble, .haoDeng: true
    default: false
    }
  }
}

/// The classic effects most controllers have built in.
enum ClassicEffect: Sendable {
  case jump3, jump7, fade3, fade7
  case pulseRed, pulseGreen, pulseBlue, pulseYellow, pulseCyan, pulsePurple, pulseWhite
  case fadeRedGreen, fadeRedBlue, fadeGreenBlue
  case strobe7, strobeRed, strobeGreen, strobeBlue, strobeYellow, strobeCyan, strobePurple, strobeWhite
  case breathe7

  /// Mode numbers for ELK-BLEDOM controllers (0x87–0x9C).
  var bledomCode: UInt8? {
    switch self {
    case .jump3: 0x87
    case .jump7: 0x88
    case .fade3: 0x89
    case .fade7: 0x8A
    case .pulseRed: 0x8B
    case .pulseGreen: 0x8C
    case .pulseBlue: 0x8D
    case .pulseYellow: 0x8E
    case .pulseCyan: 0x8F
    case .pulsePurple: 0x90
    case .pulseWhite: 0x91
    case .fadeRedGreen: 0x92
    case .fadeRedBlue: 0x93
    case .fadeGreenBlue: 0x94
    case .strobe7: 0x95
    case .strobeRed: 0x96
    case .strobeGreen: 0x97
    case .strobeBlue: 0x98
    case .strobeYellow: 0x99
    case .strobeCyan: 0x9A
    case .strobePurple: 0x9B
    case .strobeWhite: 0x9C
    case .breathe7: nil
    }
  }

  /// LED+LAMP controllers share the ELK-BLEDOM numbers and add a seven-color breathe.
  var ledbleCode: UInt8? {
    self == .breathe7 ? 0x9D : bledomCode
  }

  /// Mode numbers for Triones and Magic Home controllers (0x25–0x38).
  var trionesCode: UInt8? {
    switch self {
    case .fade7: 0x25
    case .pulseRed: 0x26
    case .pulseGreen: 0x27
    case .pulseBlue: 0x28
    case .pulseYellow: 0x29
    case .pulseCyan: 0x2A
    case .pulsePurple: 0x2B
    case .pulseWhite: 0x2C
    case .fadeRedGreen: 0x2D
    case .fadeRedBlue: 0x2E
    case .fadeGreenBlue: 0x2F
    case .strobe7: 0x30
    case .strobeRed: 0x31
    case .strobeGreen: 0x32
    case .strobeBlue: 0x33
    case .strobeYellow: 0x34
    case .strobeCyan: 0x35
    case .strobePurple: 0x36
    case .strobeWhite: 0x37
    case .jump7: 0x38
    case .jump3, .fade3, .breathe7: nil
    }
  }
}

/// Builds the bytes each controller family expects.
enum LEDCommand {
  static func power(_ on: Bool, family: ControllerFamily) -> [Data] {
    let bytes: [UInt8]
    switch family {
    case .elk:
      bytes = on ? [0x7E, 0x04, 0x04, 0xF0, 0x00, 0x01, 0xFF, 0x00, 0xEF] : [0x7E, 0x04, 0x04, 0x00, 0x00, 0x00, 0xFF, 0x00, 0xEF]
    case .melk:
      bytes = on ? [0x7E, 0x04, 0x04, 0x01, 0x00, 0x01, 0xFF, 0x00, 0xEF] : [0x7E, 0x04, 0x04, 0x00, 0x00, 0x00, 0xFF, 0x00, 0xEF]
    case .keepsmileClassic:
      bytes = on ? [0x7E, 0x04, 0x04, 0xF0, 0x01, 0x01, 0xFF, 0x00, 0xEF] : [0x7E, 0x04, 0x04, 0x10, 0x01, 0x00, 0xFF, 0x00, 0xEF]
    case .triones:
      bytes = on ? [0xCC, 0x23, 0x33] : [0xCC, 0x24, 0x33]
    case .ledble:
      bytes = on ? [0x7E, 0xFF, 0x04, 0x01, 0x00, 0xFF, 0xFF, 0x00, 0xEF] : [0x7E, 0xFF, 0x04, 0x00, 0x00, 0xFF, 0xFF, 0x00, 0xEF]
    case .bjled:
      bytes = on ? [0x69, 0x96, 0x06, 0x01, 0x01] : [0x69, 0x96, 0x02, 0x01, 0x00]
    case .keepsmile:
      bytes = on ? [0x5B, 0xF0, 0x00, 0xB5] : [0x5B, 0x0F, 0x00, 0xB5]
    case .zengge:
      return [checksummed(on ? [0x71, 0x23, 0x0F] : [0x71, 0x24, 0x0F])]
    case .haoDeng:
      // Mesh commands are an opcode and its parameters; they're encrypted when sent.
      bytes = on ? [0xD0, 0xFF, 0x01, 0x01] : [0xD0, 0xFF, 0x01, 0x00]
    }
    return [Data(bytes)]
  }

  static func color(_ channels: (UInt8, UInt8, UInt8), family: ControllerFamily) -> Data {
    let (r, g, b) = channels
    switch family {
    case .elk, .melk: return Data([0x7E, 0x07, 0x05, 0x03, r, g, b, 0x10, 0xEF])
    case .keepsmileClassic: return Data([0x7E, 0x07, 0x05, 0x03, r, g, b, 0x00, 0xEF])
    case .triones: return Data([0x56, r, g, b, 0x00, 0xF0, 0xAA])
    case .ledble: return Data([0x7E, 0xFF, 0x05, 0x03, r, g, b, 0xFF, 0xEF])
    case .bjled: return Data([0x69, 0x96, 0x05, 0x02, r, g, b])
    case .keepsmile: return Data([0x5A, 0x00, 0x01, r, g, b, 0x00, 0x64, 0x00, 0xA5])
    case .zengge: return checksummed([0x31, r, g, b, 0x00, 0x00, 0x0F])
    case .haoDeng: return Data([0xE2, 0xFF, 0x60, r, g, b])
    }
  }

  /// The controller's own dimmer, 0–100. Used for built-in effects, which can't be dimmed any other way.
  static func hardwareBrightness(_ percent: Int, family: ControllerFamily) -> Data? {
    let level = UInt8(min(max(percent, 1), 100))
    switch family {
    case .elk: return Data([0x7E, 0x00, 0x01, level, 0x00, 0x00, 0x00, 0x00, 0xEF])
    case .melk: return Data([0x7E, 0x04, 0x01, level, 0xFF, 0x00, 0xFF, 0x00, 0xEF])
    case .keepsmileClassic: return Data([0x7E, 0x04, 0x01, level, 0xFF, 0xFF, 0xFF, 0x00, 0xEF])
    case .ledble: return Data([0x7E, 0xFF, 0x01, level, 0x00, 0xFF, 0xFF, 0xFF, 0xEF])
    // Sets the level of both the color and white channels.
    case .haoDeng: return Data([0xD0, 0xFF, 0x02, level, 0x03])
    default: return nil
    }
  }

  /// Frames that start a built-in effect at `speed` (0 slow … 1 fast), or nil if the controller lacks it.
  static func effect(_ effect: ClassicEffect, speed: Double, family: ControllerFamily) -> [Data]? {
    let speed = min(max(speed, 0), 1)
    let percent = UInt8((speed * 100).rounded())
    let delay = UInt8(31 - Int((speed * 30).rounded()))
    switch family {
    case .elk:
      guard let code = effect.bledomCode else { return nil }
      return [
        Data([0x7E, 0x00, 0x03, code, 0x03, 0x00, 0x00, 0x00, 0xEF]),
        Data([0x7E, 0x00, 0x02, percent, 0x00, 0x00, 0x00, 0x00, 0xEF]),
      ]
    case .ledble:
      guard let code = effect.ledbleCode else { return nil }
      return [
        Data([0x7E, 0xFF, 0x03, code, 0x03, 0xFF, 0xFF, 0xFF, 0xEF]),
        Data([0x7E, 0xFF, 0x02, percent, 0x00, 0xFF, 0xFF, 0xFF, 0xEF]),
      ]
    case .triones:
      guard let code = effect.trionesCode else { return nil }
      return [Data([0xBB, code, delay, 0x44])]
    case .zengge:
      guard let code = effect.trionesCode else { return nil }
      return [checksummed([0x61, code, delay, 0x0F])]
    case .haoDeng:
      // The same 20 effects as Triones, numbered from 1, then speed (lower is faster) and level.
      guard let code = effect.trionesCode else { return nil }
      return [Data([0xED, 0xFF, code - 0x24, delay, 100])]
    default:
      return nil
    }
  }

  /// Switches the controller's own microphone on or off, so the strip reacts to sound in the room by itself.
  static func builtInMic(_ on: Bool, family: ControllerFamily) -> Data? {
    guard family.hasBuiltInMicCommands else { return nil }
    return Data([0x7E, 0x04, 0x07, on ? 0x01 : 0x00, 0xFF, 0xFF, 0xFF, 0x00, 0xEF])
  }

  /// How strongly the controller's own microphone reacts, 0–100.
  static func builtInMicSensitivity(_ percent: Int, family: ControllerFamily) -> Data? {
    guard family.hasBuiltInMicCommands else { return nil }
    return Data([0x7E, 0x04, 0x06, UInt8(min(max(percent, 0), 100)), 0xFF, 0xFF, 0xFF, 0x00, 0xEF])
  }

  /// Frames some controllers need right after connecting.
  static func handshake(family: ControllerFamily, date: Date = .now) -> [Data] {
    switch family {
    case .ledble:
      let parts = Calendar(identifier: .gregorian).dateComponents([.weekday, .hour, .minute], from: date)
      let weekIndex = [7, 1, 2, 3, 4, 5, 6][max(0, min(6, (parts.weekday ?? 1) - 1))]
      let dayAndHour = UInt8((weekIndex << 5) | (parts.hour ?? 0))
      return [Data([0x2A, 0x02, 0xA1, 0x23, 0x45, 0x67, dayAndHour, UInt8(parts.minute ?? 0), 0xAF])]
    case .keepsmile:
      // Keeps newer Keepsmile controllers from dropping the connection.
      return [Data([0x5F, 0x01, 0x00, 0xF5])]
    default:
      return []
    }
  }

  /// Magic Home Bluetooth controllers wrap every command in a small transport header.
  static func zenggeWrap(_ payload: Data, sequence: UInt8) -> Data {
    let count = payload.count
    var packet = Data([
      0x00, sequence, 0x80, 0x00,
      UInt8((count >> 8) & 0xFF), UInt8(count & 0xFF), UInt8((count + 1) & 0xFF), 0x0B,
    ])
    packet.append(payload)
    return packet
  }

  private static func checksummed(_ bytes: [UInt8]) -> Data {
    let sum = bytes.reduce(0) { $0 + Int($1) }
    return Data(bytes + [UInt8(truncatingIfNeeded: sum)])
  }
}

/// Recognizes LED controllers from their names, advertised services and characteristics.
enum LEDIdentification {
  struct Match {
    var family: ControllerFamily
    var write: CBCharacteristic
    var notify: CBCharacteristic?
    /// Where Hao Deng mesh controllers take their login.
    var pair: CBCharacteristic?
  }

  private static let knownServices: Set<CBUUID> = Set(
    ["FFF0", "FFD5", "FFD0", "FFE5", "FFE0", "EE00", "AFD0", "AE00", "FFFF"].map { CBUUID(string: $0) }
  )

  private static let namePrefixes = [
    "ELK", "MELK", "BLEDOM", "XSL-", "CLK-", "DUOCO", "LEDBLE", "LEDBLUE", "TRIONES", "QHM", "DREAM",
    "FLASH", "HAPPY", "ZJ-", "BJ_LED", "MOHUAN", "KS03", "KS04", "LEDNETWF", "IOTWF", "IOTB", "LED",
    "ZENGGEMESH",
  ]

  static func isLikelyLED(name: String, services: [CBUUID], manufacturerData: Data?) -> Bool {
    let upper = name.uppercased()
    if namePrefixes.contains(where: { upper.hasPrefix($0) }) || upper.contains("LED") { return true }
    if services.contains(where: { knownServices.contains($0) || $0 == TelinkMesh.service }) { return true }
    if TelinkMesh.advertisement(from: manufacturerData) != nil { return true }
    // Magic Home controllers advertise company IDs 0x5A00–0x5AFF.
    if let data = manufacturerData, data.count >= 2, data[data.startIndex + 1] == 0x5A { return true }
    return false
  }

  /// A best guess from the advertised name, before connecting.
  static func guessFamily(fromName name: String, manufacturerData: Data? = nil) -> ControllerFamily? {
    let upper = name.uppercased()
    if upper == "ZENGGEMESH" || TelinkMesh.advertisement(from: manufacturerData) != nil { return .haoDeng }
    if upper.hasPrefix("MELK") { return .melk }
    if upper.hasPrefix("KS03-") || upper.hasPrefix("KS04-") { return .keepsmileClassic }
    if upper.hasPrefix("KS0") { return .keepsmile }
    if upper.hasPrefix("ELK") || upper.hasPrefix("XSL") || upper.hasPrefix("CLK") || upper.contains("BLEDOM") || upper.hasPrefix("DUOCO") {
      return .elk
    }
    if ["TRIONES", "LEDBLUE", "QHM", "DREAM", "FLASH", "HAPPY", "ZJ-"].contains(where: { upper.hasPrefix($0) }) {
      return .triones
    }
    if upper.hasPrefix("BJ_LED") || upper.hasPrefix("MOHUAN") { return .bjled }
    if upper.hasPrefix("LEDNETWF") || upper.hasPrefix("IOTWF") || upper.hasPrefix("IOTB") { return .zengge }
    if upper.hasPrefix("LEDBLE") { return .ledble }
    return nil
  }

  /// Picks the family and characteristics from what a connected controller offers.
  static func match(name: String, characteristics: [CBCharacteristic]) -> Match? {
    func find(_ uuid: String, in service: String? = nil) -> CBCharacteristic? {
      let target = CBUUID(string: uuid)
      let serviceID = service.map { CBUUID(string: $0) }
      return characteristics.first { characteristic in
        guard characteristic.uuid == target else { return false }
        guard let serviceID else { return true }
        return characteristic.service?.uuid == serviceID
      }
    }
    let upper = name.uppercased()

    if let write = characteristics.first(where: { $0.uuid == TelinkMesh.commandCharacteristic }),
      let pair = characteristics.first(where: { $0.uuid == TelinkMesh.pairCharacteristic })
    {
      return Match(family: .haoDeng, write: write, notify: nil, pair: pair)
    }
    if let write = find("FF01", in: "FFFF") {
      return Match(family: .zengge, write: write, notify: find("FF02"))
    }
    if let write = find("FFD9") ?? find("FFE9") {
      return Match(family: .triones, write: write, notify: find("FFD4") ?? find("FFE4"))
    }
    if let write = find("EE01") {
      return Match(family: .bjled, write: write, notify: nil)
    }
    if let write = find("AFD1") {
      return Match(family: .keepsmile, write: write, notify: find("AFD2"))
    }
    if let write = find("AE01") {
      return Match(family: .keepsmile, write: write, notify: find("AE02"))
    }
    if let write = find("FFF3") {
      if upper.hasPrefix("MELK") { return Match(family: .melk, write: write, notify: nil) }
      if upper.hasPrefix("KS03-") || upper.hasPrefix("KS04-") {
        return Match(family: .keepsmileClassic, write: write, notify: nil)
      }
      if upper.hasPrefix("KS0") { return Match(family: .keepsmile, write: write, notify: nil) }
      return Match(family: .elk, write: write, notify: nil)
    }
    if let write = find("FFE1", in: "FFE0") {
      return Match(family: .ledble, write: write, notify: write)
    }
    return nil
  }
}
