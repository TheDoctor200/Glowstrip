import CoreBluetooth
import Foundation

/// The command languages spoken by common Bluetooth LED strip controllers.
enum ControllerFamily: String, Codable, CaseIterable, Identifiable, Sendable {
  case elk, melk, keepsmileClassic, triones, ledble, bjled, keepsmile, zengge, haoDeng
  case bledob, xrocker, dmrrba, spled, banlanx60, banlanx61, banlanx62, banlanx63
  case govee, goveeSegments, idealStrip, idealTree, helloFairy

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
    case .bledob: "ELK-BLEDOB"
    case .xrocker: "X Rocker"
    case .dmrrba: "DMRRBA"
    case .spled: "SP110E (LED Hue)"
    case .banlanx60: "BanlanX SP602E / SP608E"
    case .banlanx61: "BanlanX SP611E – SP621E"
    case .banlanx62: "BanlanX SP613E – SP624E"
    case .banlanx63: "BanlanX SP630E – SP64AE"
    case .govee: "Govee"
    case .goveeSegments: "Govee (Segments)"
    case .idealStrip: "iDeal LED"
    case .idealTree: "iDeal LED Tree & Curtain"
    case .helloFairy: "Hello Fairy"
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
    case .haoDeng: "Hao Deng, Koopower"
    case .bledob: "Lotus Lantern, models named ELK-BLEDOB or ELK-BLEDOM0E"
    case .xrocker: "X Rocker gaming chairs and desks"
    case .dmrrba: "Models named DMRRBA"
    case .spled: "LED Hue"
    case .banlanx60, .banlanx61, .banlanx62, .banlanx63: "BanlanX"
    case .govee: "Govee Home"
    case .goveeSegments: "Govee Home, models H6053, H6072, H6102 and H6199"
    case .idealStrip: "iDeal LED, models named ISP-"
    case .idealTree: "iDeal LED, models named ULK- or IDL-"
    case .helloFairy: "Hello Fairy"
    }
  }

  /// Every family, most common first.
  static let byPopularity: [ControllerFamily] = [
    .elk, .triones, .haoDeng, .zengge, .ledble, .govee, .goveeSegments, .bjled, .keepsmile, .keepsmileClassic,
    .melk, .bledob, .spled, .banlanx60, .banlanx61, .banlanx62, .banlanx63, .idealStrip, .idealTree, .helloFairy,
    .xrocker, .dmrrba,
  ]

  /// The shortest gap between writes the controller reliably accepts.
  var minimumWriteInterval: TimeInterval {
    switch self {
    case .triones: 0.03
    case .ledble, .zengge, .govee, .goveeSegments, .idealStrip, .idealTree, .xrocker: 0.05
    case .haoDeng, .helloFairy: 0.06
    default: 0.04
    }
  }

  /// How long to wait after connecting before the first command.
  var setupDelay: TimeInterval {
    switch self {
    case .zengge: 0.5
    case .ledble: 0.3
    case .haoDeng: 0.1
    case .idealStrip, .idealTree: 0.8
    default: 0.05
    }
  }

  /// Whether the controller has its own clock and can switch itself on and off.
  /// It holds one time to switch on and one to switch off, each repeating on chosen weekdays.
  var hasControllerTimers: Bool {
    self == .elk || self == .bledob
  }

  /// Whether Glowstrip knows how to switch on a microphone built into the controller.
  var hasBuiltInMicCommands: Bool {
    self == .elk || self == .melk
  }

  var hasHardwareBrightness: Bool {
    switch self {
    case .elk, .melk, .keepsmileClassic, .ledble, .haoDeng, .bledob, .xrocker, .dmrrba, .spled: true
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
    case .bledob:
      bytes = on ? [0x7E, 0x07, 0x04, 0xFF, 0x00, 0x01, 0x02, 0x01, 0xEF] : [0x7E, 0x07, 0x04, 0x00, 0x00, 0x00, 0x02, 0x01, 0xEF]
    case .xrocker:
      bytes = [0x7B, 0xFF, 0x04, on ? 0x01 : 0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0xBF]
    case .dmrrba:
      bytes = [0x5A, 0x01, 0x02, on ? 0x01 : 0x00]
    case .spled:
      bytes = [0x00, 0x00, 0x00, on ? 0xAA : 0xAB]
    // BanlanX controllers only show a color in their solid mode, so choose it when switching on.
    case .banlanx60:
      let power = Data([0x88, 0x82, 0x02, 0xFF, on ? 0x01 : 0x00])
      return on ? [power, Data([0x88, 0x83, 0x02, 0xFF, 0x19])] : [power]
    case .banlanx61:
      let power = Data([0xA0, 0x62, 0x01, on ? 0x01 : 0x00])
      return on ? [power, Data([0xA0, 0x63, 0x01, 0xBE])] : [power]
    case .banlanx62:
      let power = Data([0x0F, 0x01, on ? 0x01 : 0x00])
      return on ? [power, Data([0x15, 0x01, 0x63])] : [power]
    case .banlanx63:
      let power = banlanx(0x50, [on ? 0x01 : 0x00])
      return on ? [power, banlanx(0x53, [0x01, 0x01])] : [power]
    case .govee, .goveeSegments:
      return [govee(0x33, 0x01, [on ? 0x01 : 0x00])]
    case .idealStrip:
      return [ideal(0x05, "TURN", [on ? 0x01 : 0x00])]
    case .idealTree:
      return [ideal(0x06, on ? "LEDON" : "LEDOFF", [])]
    case .helloFairy:
      return [checksummed([0xAA, 0x02, 0x01, on ? 0x01 : 0x00])]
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
    case .bledob: return Data([0x7E, 0x07, 0x05, 0x03, r, g, b, 0x0A, 0xEF])
    case .xrocker: return Data([0x7B, 0xFF, 0x05, 0x03, r, g, b, 0xFF, 0xBF])
    case .dmrrba: return Data([0x5A, 0x07, 0x01, r, g, b])
    case .spled: return Data([r, g, b, 0x1E])
    case .banlanx60: return Data([0x88, 0x89, 0x05, 0xFF, r, g, b, 0xFF])
    case .banlanx61: return Data([0xA0, 0x69, 0x04, r, g, b, 0xFF])
    case .banlanx62: return Data([0x13, 0x04, r, g, b, 0xFF])
    case .banlanx63: return banlanx(0x52, [r, g, b, 0xFF])
    case .govee: return govee(0x33, 0x05, [0x02, r, g, b])
    case .goveeSegments: return govee(0x33, 0x05, [0x15, 0x01, r, g, b, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFF, 0x7F])
    case .idealStrip: return ideal(0x0F, "SGLS", [0x00, 0x00, 0x64, 0x32, r, g, b, r, g, b, 0x64])
    case .idealTree: return ideal(0x07, "COLO", [g, r, b])
    case .helloFairy:
      let hsv = RGB(Double(r) / 255, Double(g) / 255, Double(b) / 255).hsv
      let hue = min(Int(hsv.hue * 360), 359)
      let saturation = Int((hsv.saturation * 1000).rounded())
      let value = Int((hsv.value * 1000).rounded())
      let words = [hue, saturation, value].flatMap { [UInt8($0 >> 8), UInt8($0 & 0xFF)] }
      return checksummed([0xAA, 0x03, 0x07, 0x01] + words)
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
    case .bledob: return Data([0x7E, 0x04, 0x01, level, 0x01, 0xFF, 0x02, 0x01, 0xEF])
    case .xrocker: return Data([0x7B, 0x04, 0x01, level, 0xFF, 0xFF, 0xFF, 0xFF, 0xBF])
    case .dmrrba: return Data([0x5A, 0x03, 0x01, level, 0x00])
    case .spled: return Data([UInt8(Int(level) * 255 / 100), 0x00, 0x00, 0x2A])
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
    case .bledob:
      guard let code = effect.bledomCode else { return nil }
      return [
        Data([0x7E, 0x07, 0x03, code, 0x03, 0xFF, 0xFF, 0x00, 0xEF]),
        Data([0x7E, 0x07, 0x02, percent, 0x00, 0x00, 0x00, 0x00, 0xEF]),
      ]
    case .xrocker:
      guard let code = effect.bledomCode else { return nil }
      return [
        Data([0x7B, 0xFF, 0x03, code, 0x03, 0xFF, 0xFF, 0xFF, 0xBF]),
        Data([0x7B, 0xFF, 0x02, percent, 0xFF, 0xFF, 0xFF, 0xFF, 0xBF]),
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

  /// A frame that stops the controller from hanging up when it hears nothing for a few seconds.
  static func keepAlive(family: ControllerFamily) -> Data? {
    switch family {
    case .govee, .goveeSegments: govee(0xAA, 0x01, [])
    default: nil
    }
  }

  // MARK: Controller timers

  /// Sets the controller's clock, which it loses whenever it's unplugged.
  static func clock(_ date: Date, calendar: Calendar = .current, family: ControllerFamily) -> Data? {
    guard family.hasControllerTimers else { return nil }
    let parts = calendar.dateComponents([.weekday, .hour, .minute, .second], from: date)
    let weekday = Weekday(calendarWeekday: parts.weekday ?? 2)
    return Data([
      0x7E, 0x07, 0x83, UInt8(parts.hour ?? 0), UInt8(parts.minute ?? 0), UInt8(parts.second ?? 0),
      UInt8(weekday.rawValue), 0xFF, 0xEF,
    ])
  }

  /// Sets the controller's time to switch on or off, or clears it when `minute` is nil.
  static func timer(on: Bool, minute: Int?, weekdays: Set<Weekday>, family: ControllerFamily) -> Data? {
    guard family.hasControllerTimers else { return nil }
    let days = weekdays.reduce(UInt8(0)) { $0 | 1 << UInt8($1.rawValue - 1) }
    let isSet = minute != nil && days != 0
    let time = minute ?? 0
    // The controller really does use 0 for on and 1 for off here.
    return Data([
      0x7E, 0x08, 0x82, UInt8(time / 60), UInt8(time % 60), 0x00, on ? 0x00 : 0x01,
      isSet ? days | 0x80 : 0x00, 0xEF,
    ])
  }

  // MARK: Framing

  private static func banlanx(_ command: UInt8, _ payload: [UInt8]) -> Data {
    Data([0x53, command, 0x00, 0x01, 0x00, UInt8(payload.count)] + payload)
  }

  /// Govee frames are 19 bytes, padded with zeros, and a checksum that combines them all.
  private static func govee(_ kind: UInt8, _ command: UInt8, _ payload: [UInt8]) -> Data {
    var frame = [kind, command] + payload
    frame += [UInt8](repeating: 0, count: 19 - frame.count)
    return Data(frame + [frame.reduce(0, ^)])
  }

  private static let idealKey: [UInt8] = [
    0x34, 0x52, 0x2A, 0x5B, 0x7A, 0x6E, 0x49, 0x2C, 0x08, 0x09, 0x0A, 0x9D, 0x8D, 0x2A, 0x23, 0xF8,
  ]

  /// iDeal LED frames are a length, a command word and its values, padded to 16 bytes and encrypted.
  private static func ideal(_ length: UInt8, _ word: String, _ values: [UInt8]) -> Data {
    var frame = [length] + Array(word.utf8) + values
    frame += [UInt8](repeating: 0, count: 16 - frame.count)
    return Data(AES128.encrypt(key: idealKey, frame) ?? frame)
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

  /// Services that LED controllers offer, for finding ones that are already connected to this iPhone.
  static let services: [CBUUID] = ["FFF0", "FFD5", "FFD0", "FFE5", "FFE0", "E0FF", "EE00", "AFD0", "AE00", "FFFF"]
    .map { CBUUID(string: $0) } + [TelinkMesh.service]

  private static let knownServices = Set(services)

  private static let namePrefixes = [
    "ELK", "MELK", "BLEDOM", "XSL-", "CLK-", "DUOCO", "LEDBLE", "LEDBLUE", "TRIONES", "QHM", "DREAM",
    "FLASH", "HAPPY", "ZJ-", "BJ_LED", "MOHUAN", "KS03", "KS04", "LEDNETWF", "IOTWF", "IOTB", "LED",
    "ZENGGEMESH",
  ]

  static func isLikelyLED(name: String, services: [CBUUID], manufacturerData: Data?) -> Bool {
    let upper = name.uppercased()
    if namePrefixes.contains(where: { upper.hasPrefix($0) }) || upper.contains("LED") { return true }
    if services.contains(where: { knownServices.contains($0) }) { return true }
    if guessFamily(fromName: name, manufacturerData: manufacturerData) != nil { return true }
    // Magic Home controllers advertise company IDs 0x5A00–0x5AFF.
    if let data = manufacturerData, data.count >= 2, data[data.startIndex + 1] == 0x5A { return true }
    return false
  }

  /// A best guess from the advertised name, before connecting.
  static func guessFamily(fromName name: String, manufacturerData: Data? = nil) -> ControllerFamily? {
    let upper = name.uppercased()
    func starts(_ prefixes: String...) -> Bool { prefixes.contains { upper.hasPrefix($0) } }

    if upper == "ZENGGEMESH" || TelinkMesh.advertisement(from: manufacturerData) != nil { return .haoDeng }
    if let family = idealFamily(name: upper, manufacturerData: manufacturerData) { return family }
    if let family = banlanxFamily(name: upper) { return family }
    if let family = goveeFamily(name: upper) { return family }
    if starts("SP110E") { return .spled }
    if starts("HELLO FAIRY") { return .helloFairy }
    if starts("XROCKER") { return .xrocker }
    if starts("DMRRBA") { return .dmrrba }
    if starts("MELK") { return .melk }
    if starts("KS03-", "KS04-") { return .keepsmileClassic }
    if starts("KS0") { return .keepsmile }
    if starts("ELK-BLEDOB", "ELK-BLEDOM0E") { return .bledob }
    if starts("ELK", "XSL", "CLK", "DUOCO", "LED LIGHT STRIP") || upper.contains("BLEDOM") { return .elk }
    if starts("TRIONES", "LEDBLUE", "QHM", "DREAM", "FLASH", "HAPPY", "ZJ-") { return .triones }
    if starts("BJ_LED", "MOHUAN") { return .bjled }
    if starts("LEDNETWF", "IOTWF", "IOTB") { return .zengge }
    if starts("LEDBLE", "JACKYLED") { return .ledble }
    return nil
  }

  /// BanlanX controllers advertise their model, such as SP611E, unless they've been renamed.
  private static func banlanxFamily(name: String) -> ControllerFamily? {
    guard name.hasPrefix("SP6"), name.count >= 6 else { return nil }
    switch name.prefix(6) {
    case "SP602E", "SP608E": return .banlanx60
    case "SP611E", "SP617E", "SP620E", "SP621E": return .banlanx61
    case "SP613E", "SP614E", "SP623E", "SP624E": return .banlanx62
    default: return name.hasPrefix("SP63") || name.hasPrefix("SP64") ? .banlanx63 : nil
    }
  }

  /// Govee names its lights by model, such as Govee_H6159_1A2B. Other Govee products aren't lights.
  private static func goveeFamily(name: String) -> ControllerFamily? {
    let brands = ["IHOMENT_", "GOVEE_", "GBK_", "MINGER_"]
    guard let brand = brands.first(where: { name.hasPrefix($0) }) else { return nil }
    let model = name.dropFirst(brand.count).prefix(5)
    guard model.hasPrefix("H6") || model.hasPrefix("H70") else { return nil }
    return ["H6053", "H6072", "H6102", "H6199"].contains(String(model)) ? .goveeSegments : .govee
  }

  /// iDeal LED lights say in their advertisement which of the app's two command sets they take.
  private static func idealFamily(name: String, manufacturerData: Data?) -> ControllerFamily? {
    if let data = manufacturerData.map(Array.init), data.count >= 5, Array(data[0..<4]) == [0x54, 0x52, 0x00, 0x61] {
      switch data[4] {
      case 0x0D, 0x0E, 0x18...0x1C: return .idealTree
      case 0x10, 0x11: return .idealStrip
      default: break
      }
    }
    if name.hasPrefix("ULK-") || name.hasPrefix("IDL-") { return .idealTree }
    return name.hasPrefix("ISP-") ? .idealStrip : nil
  }

  /// Picks the family and characteristics from what a connected controller offers.
  ///
  /// Several brands share the same characteristics, so `hint`, the guess from the advertisement, settles
  /// which one it is. `forced` is the type a person chose, which also covers controllers with unknown
  /// characteristics: their commands then go to the most likely one.
  static func match(
    name: String, hint: ControllerFamily? = nil, forced: ControllerFamily? = nil, characteristics: [CBCharacteristic]
  ) -> Match? {
    let found = match(name: name, hint: forced ?? hint, characteristics: characteristics)
    guard let forced, forced != .haoDeng, found?.family != forced, found?.pair == nil else { return found }
    let isWritable: (CBCharacteristic) -> Bool = { !$0.properties.isDisjoint(with: [.write, .writeWithoutResponse]) }
    // Sixteen-bit IDs below 0x3000 belong to the Bluetooth standard, such as the device's name.
    let isVendor: (CBCharacteristic) -> Bool = { characteristic in
      let data = characteristic.uuid.data
      return data.count != 2 || data[data.startIndex] >= 0x30
    }
    guard let write = found?.write ?? characteristics.first(where: { isWritable($0) && isVendor($0) }) else { return nil }
    return Match(family: forced, write: write, notify: found?.notify)
  }

  private static func match(name: String, hint: ControllerFamily?, characteristics: [CBCharacteristic]) -> Match? {
    func find(_ uuid: String, in service: String? = nil) -> CBCharacteristic? {
      let target = CBUUID(string: uuid)
      let serviceID = service.map { CBUUID(string: $0) }
      return characteristics.first { characteristic in
        guard characteristic.uuid == target else { return false }
        guard let serviceID else { return true }
        return characteristic.service?.uuid == serviceID
      }
    }
    let guess = guessFamily(fromName: name) ?? hint

    if let write = characteristics.first(where: { $0.uuid == TelinkMesh.commandCharacteristic }),
      let pair = characteristics.first(where: { $0.uuid == TelinkMesh.pairCharacteristic })
    {
      let status = characteristics.first { $0.uuid == TelinkMesh.statusCharacteristic }
      return Match(family: .haoDeng, write: write, notify: status, pair: pair)
    }
    if let write = find("00010203-0405-0607-0809-0A0B0C0D2B11") {
      let notify = find("00010203-0405-0607-0809-0A0B0C0D2B10")
      return Match(family: guess == .goveeSegments ? .goveeSegments : .govee, write: write, notify: notify)
    }
    if let write = find("D44BC439-ABFD-45A2-B575-925416129600") {
      // The advertisement states the type outright, so it counts for more than the name.
      let family = [hint, guess].compactMap { $0 }.first { $0 == .idealTree || $0 == .idealStrip } ?? .idealStrip
      return Match(family: family, write: write, notify: find("D44BC439-ABFD-45A2-B575-925416129601"))
    }
    if let write = find("49535343-8841-43F4-A8D4-ECBE34729BB3"), guess == .helloFairy {
      return Match(family: .helloFairy, write: write, notify: find("49535343-1E4D-4BD9-BA61-23C647249616"))
    }
    if let write = find("6E400002-B5A3-F393-E0A9-E50E24DCCA9E"), guess == .dmrrba {
      return Match(family: .dmrrba, write: write, notify: nil)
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
      let families: Set<ControllerFamily> = [.melk, .keepsmileClassic, .keepsmile, .bledob]
      return Match(family: guess.flatMap { families.contains($0) ? $0 : nil } ?? .elk, write: write, notify: nil)
    }
    if let write = find("FFE1", in: "FFE0") ?? find("FFE1", in: "E0FF") {
      let families: Set<ControllerFamily> = [.spled, .banlanx60, .banlanx61, .banlanx62, .banlanx63, .xrocker]
      return Match(family: guess.flatMap { families.contains($0) ? $0 : nil } ?? .ledble, write: write, notify: write)
    }
    return nil
  }
}
