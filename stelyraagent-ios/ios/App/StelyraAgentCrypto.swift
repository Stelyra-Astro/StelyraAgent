import CryptoKit
import Foundation

enum SHA256Digest {
    static func hash(_ data: Data) -> Data {
        Data(SHA256.hash(data: data))
    }
}

extension Data {
    var hex: String { map { String(format: "%02x", $0) }.joined() }
}
