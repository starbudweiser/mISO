import CryptoKit
import Foundation

/// Calcul SHA-256 en flux (blocs de 1 Mo) sans charger l'image en mémoire.
public enum HashVerifier {
    public static func sha256(of url: URL, progress: (@Sendable (Double) -> Void)? = nil) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            guard FileManager.default.fileExists(atPath: url.path) else {
                throw MISOError.fileNotFound(url.path)
            }
            let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
            let total = (attrs[.size] as? Int64) ?? 0
            let fh = try FileHandle(forReadingFrom: url)
            defer { try? fh.close() }

            var hasher = SHA256()
            var readTotal: Int64 = 0
            let chunkSize = 1 << 20
            while let chunk = try fh.read(upToCount: chunkSize), !chunk.isEmpty {
                try Task.checkCancellation()
                hasher.update(data: chunk)
                readTotal += Int64(chunk.count)
                if total > 0 {
                    progress?(Double(readTotal) / Double(total))
                }
            }
            return hasher.finalize().map { String(format: "%02x", $0) }.joined()
        }.value
    }
}
