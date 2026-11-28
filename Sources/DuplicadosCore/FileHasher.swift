import CryptoKit
import Foundation

enum FileHasher {
    static let chunkSize = 1024 * 1024

    /// SHA-256 de los primeros `limit` bytes (o del archivo entero si `limit` es nil).
    static func sha256(of url: URL, limit: Int? = nil) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        var remaining = limit ?? Int.max
        while remaining > 0 {
            let toRead = min(chunkSize, remaining)
            guard let data = try handle.read(upToCount: toRead), !data.isEmpty else { break }
            hasher.update(data: data)
            remaining -= data.count
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
