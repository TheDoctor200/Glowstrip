import CoreBluetooth
import Foundation

/// The Telink Bluetooth mesh protocol used by Hao Deng (Zengge) controllers.
///
/// A controller only accepts commands after a login with its mesh name and password.
/// Factory-fresh controllers use Zengge's defaults; the Hao Deng app replaces them with
/// account-specific ones. Every command is encrypted with the session key from the login
/// and the controller's address, which it broadcasts in its advertisement.
enum TelinkMesh {
  static let defaultName = "ZenggeMesh"
  static let defaultPassword = "ZenggeTechnology"

  static let service = CBUUID(string: "00010203-0405-0607-0809-0A0B0C0D1910")
  static let commandCharacteristic = CBUUID(string: "00010203-0405-0607-0809-0A0B0C0D1912")
  static let statusCharacteristic = CBUUID(string: "00010203-0405-0607-0809-0A0B0C0D1911")
  static let pairCharacteristic = CBUUID(string: "00010203-0405-0607-0809-0A0B0C0D1914")

  /// The mesh ID every Zengge controller uses, which is also where status requests are addressed.
  static let meshID: UInt16 = 0x0211

  /// Telink's company ID (0x0211), as the little-endian bytes that open the manufacturer data.
  private static let companyID: [UInt8] = [0x11, 0x02]
  /// Zengge puts the first two bytes of the controller's address where the company ID belongs.
  private static let zenggePrefixes: [[UInt8]] = [[0x65, 0x08], [0x1D, 0xF8], [0x6D, 0xF8]]

  struct Advertisement {
    /// The low four bytes of the controller's address, least significant first.
    var address: [UInt8]
    /// Only part of the broadcast carries the mesh address, so it can be missing.
    var meshAddress: UInt16?
  }

  /// Reads the controller's address and mesh address from its manufacturer data.
  ///
  /// Controllers broadcast two blocks: a short one with company ID (2), mesh ID (2) and address (4),
  /// and a long one that adds product (2), status (1) and mesh address (2). iOS reports either one,
  /// or both joined together. In the short one, Zengge replaces the company ID with the start of the
  /// controller's own address, so it differs between batches and can't be relied on.
  static func advertisement(from manufacturerData: Data?) -> Advertisement? {
    guard let data = manufacturerData.map(Array.init), data.count >= 8 else { return nil }
    let address = Array(data[4..<8])
    let isJoined = data.count >= 21 && Array(data[8..<10]) == companyID && Array(data[12..<16]) == address
    let start = Array(data[0..<2])
    guard isJoined || start == companyID || Array(data[2..<4]) == companyID || zenggePrefixes.contains(start) else { return nil }
    let long = isJoined ? Array(data[8...]) : (start == companyID ? data : [])
    let meshAddress = long.count >= 13 ? UInt16(long[11]) | UInt16(long[12]) << 8 : nil
    return Advertisement(address: address, meshAddress: meshAddress)
  }

  // MARK: Login

  /// The name and password of lights that use Telink's own example settings.
  static let genericLogin = (name: "telink_mesh1", password: "123")

  /// Whether a mesh name was given to the controller by someone's app account, rather than in the factory.
  static func isAccountName(_ name: String) -> Bool {
    !name.isEmpty && name != defaultName && name != genericLogin.name
  }

  static let loginAccepted: UInt8 = 0x0D
  static let loginRejected: UInt8 = 0x0E

  /// The packet written to the pair characteristic to start a login.
  static func pairPacket(name: String, password: String, random: [UInt8]) -> Data {
    let encrypted = encrypt(key: padded(random), nameXorPassword(name, password))
    return Data([0x0C] + random + encrypted.prefix(8))
  }

  /// The session key from the controller's reply, which starts with 0x0D when the login succeeds.
  static func sessionKey(name: String, password: String, random: [UInt8], reply: [UInt8]) -> [UInt8]? {
    guard reply.count >= 9, reply[0] == loginAccepted else { return nil }
    return encrypt(key: nameXorPassword(name, password), random + Array(reply[1..<9]))
  }

  // MARK: Commands

  /// Encrypts a command, given as its opcode followed by its parameters, for one controller.
  static func commandPacket(_ command: Data, sessionKey: [UInt8], address: [UInt8], destination: UInt16) -> Data? {
    guard let opcode = command.first, sessionKey.count == 16, address.count == 4 else { return nil }
    let sequence = (0..<3).map { _ in UInt8.random(in: 0...255) }
    let nonce = address + [0x01] + sequence
    var payload = [UInt8(destination & 0xFF), UInt8(destination >> 8), opcode, 0x11, 0x02] + Array(command.dropFirst())
    payload = Array(payload.prefix(15))
    payload += [UInt8](repeating: 0, count: 15 - payload.count)
    let check = checksum(key: sessionKey, nonce: nonce, payload: payload)
    let encrypted = crypt(key: sessionKey, nonce: nonce, payload: payload)
    return Data(sequence + check.prefix(2) + encrypted)
  }

  private static func checksum(key: [UInt8], nonce: [UInt8], payload: [UInt8]) -> [UInt8] {
    var check = encrypt(key: key, padded(nonce + [UInt8(payload.count)]))
    for start in stride(from: 0, to: payload.count, by: 16) {
      let block = padded(Array(payload[start..<min(start + 16, payload.count)]))
      check = encrypt(key: key, zip(check, block).map { $0 ^ $1 })
    }
    return check
  }

  private static func crypt(key: [UInt8], nonce: [UInt8], payload: [UInt8]) -> [UInt8] {
    var base = padded([0x00] + nonce)
    var result: [UInt8] = []
    for start in stride(from: 0, to: payload.count, by: 16) {
      let stream = encrypt(key: key, base)
      result += zip(stream, payload[start..<min(start + 16, payload.count)]).map { $0 ^ $1 }
      base[0] &+= 1
    }
    return result
  }

  // MARK: Primitives

  private static func nameXorPassword(_ name: String, _ password: String) -> [UInt8] {
    zip(padded(Array(name.utf8)), padded(Array(password.utf8))).map { $0 ^ $1 }
  }

  private static func padded(_ bytes: [UInt8]) -> [UInt8] {
    let block = Array(bytes.prefix(16))
    return block + [UInt8](repeating: 0, count: 16 - block.count)
  }

  /// AES-128 on one block. Telink reverses the byte order of the key, the input and the output.
  static func encrypt(key: [UInt8], _ value: [UInt8]) -> [UInt8] {
    let output = AES128.encrypt(key: padded(key).reversed(), padded(value).reversed())
    return output?.reversed() ?? [UInt8](repeating: 0, count: 16)
  }
}
