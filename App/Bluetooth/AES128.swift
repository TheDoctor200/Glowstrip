import CommonCrypto
import Foundation

/// AES-128 on a single 16-byte block, which some controllers use to scramble their commands.
enum AES128 {
  static func encrypt(key: [UInt8], _ block: [UInt8]) -> [UInt8]? {
    guard key.count == 16, block.count == 16 else { return nil }
    var output = [UInt8](repeating: 0, count: 16)
    var moved = 0
    let status = CCCrypt(
      CCOperation(kCCEncrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionECBMode),
      key, kCCKeySizeAES128, nil, block, 16, &output, 16, &moved
    )
    return status == kCCSuccess ? output : nil
  }
}
