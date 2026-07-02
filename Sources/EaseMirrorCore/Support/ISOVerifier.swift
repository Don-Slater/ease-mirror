import CryptoKit
import Foundation

enum ISOVerifier {
    private static let sumsURL = URL(
        string: "https://cdimage.ubuntu.com/releases/24.04/release/SHA256SUMS"
    )!
    private static let isoFileName = "ubuntu-24.04.4-desktop-arm64.iso"

    static func verifyDownload(at fileURL: URL) async throws {
        try await verify(fileURL: fileURL, against: isoFileName)
    }

    /// Verifies a local file against the published SHA256SUMS entry for the
    /// given file name. Used by LocalISOFinder so an adopted ISO gets exactly
    /// the same integrity guarantee as a downloaded one.
    static func verify(fileURL: URL, against fileName: String) async throws {
        let expected = try await expectedHash(for: fileName)
        let actual = try sha256Hex(of: fileURL)
        guard actual == expected else {
            throw EaseMirrorError.processFailed(
                "Ubuntu ISO checksum mismatch — download may be corrupt or tampered."
            )
        }
    }

    static func expectedHash() async throws -> String {
        try await expectedHash(for: isoFileName)
    }

    static func expectedHash(for fileName: String) async throws -> String {
        let (data, response) = try await URLSession.shared.data(from: sumsURL)
        guard let http = response as? HTTPURLResponse, (200 ... 299).contains(http.statusCode) else {
            throw EaseMirrorError.processFailed("Could not fetch Ubuntu SHA256SUMS for verification.")
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw EaseMirrorError.processFailed("Ubuntu SHA256SUMS response was unreadable.")
        }
        for line in text.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("#") || trimmed.isEmpty { continue }
            let parts = trimmed.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            guard parts.count == 2 else { continue }
            let name = parts[1].trimmingCharacters(in: CharacterSet(charactersIn: "* "))
            if name == fileName {
                return String(parts[0])
            }
        }
        throw EaseMirrorError.processFailed("Ubuntu ISO hash not found in SHA256SUMS.")
    }

    static func sha256Hex(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 1_048_576) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
