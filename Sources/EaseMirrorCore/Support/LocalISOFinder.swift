import Foundation

/// Finds an Ubuntu ISO the user already has on this Mac so first run can skip
/// the multi-GB download. Every candidate must pass SHA-256 verification
/// against Ubuntu's published SHA256SUMS before it is adopted — an unverified
/// file is never used. Lives in the core module because ISOVerifier is
/// internal to it.
public enum LocalISOFinder {
    /// Real Ubuntu desktop ISOs are ~3.3 GB; skip obviously wrong files
    /// before paying for a full-file hash.
    private static let minimumISOBytes: Int64 = 2_000_000_000

    private struct Candidate {
        let url: URL
        /// SHA256SUMS entry to verify against. Strictly-named files verify
        /// against their own name; renamed backups verify against the
        /// official default ISO name (content identity check).
        let verifyAgainstName: String
        let strictNameMatch: Bool
    }

    /// Searches the Mac and adopts the first candidate that passes checksum
    /// verification, copying (never moving) it to VMPaths.defaultUbuntuISO.
    /// Returns the source URL on success, nil when nothing verifiable exists.
    public static func findAndAdopt() async -> URL? {
        let candidates = collectCandidates()
        for candidate in candidates {
            let verified = await Task.detached(priority: .userInitiated) {
                do {
                    try await ISOVerifier.verify(
                        fileURL: candidate.url,
                        against: candidate.verifyAgainstName
                    )
                    return true
                } catch {
                    return false
                }
            }.value
            guard verified else { continue }
            if (try? adopt(candidate.url)) != nil {
                return candidate.url
            }
        }
        return nil
    }

    private static func adopt(_ source: URL) throws {
        try VMPaths.ensureLayout()
        let fm = FileManager.default
        if fm.fileExists(atPath: VMPaths.defaultUbuntuISO.path) {
            try fm.removeItem(at: VMPaths.defaultUbuntuISO)
        }
        // APFS clones on the same volume: instant, no extra disk space.
        try fm.copyItem(at: source, to: VMPaths.defaultUbuntuISO)
    }

    // MARK: - Search

    private static func collectCandidates() -> [Candidate] {
        let fm = FileManager.default
        let officialName = VMPaths.ubuntuISOURL.lastPathComponent
        var seen = Set<String>()
        var results: [Candidate] = []

        func add(_ url: URL, allowRenamed: Bool) {
            let path = url.standardizedFileURL.path
            guard path != VMPaths.defaultUbuntuISO.standardizedFileURL.path,
                  !seen.contains(path),
                  isPlausibleSize(url) else { return }
            let name = url.lastPathComponent
            if isStrictUbuntuISOName(name) {
                seen.insert(path)
                results.append(Candidate(url: url, verifyAgainstName: name, strictNameMatch: true))
            } else if allowRenamed, looksLikeRenamedUbuntuISO(name) {
                seen.insert(path)
                results.append(Candidate(url: url, verifyAgainstName: officialName, strictNameMatch: false))
            }
        }

        func scan(_ dir: URL, allowRenamed: Bool, depth: Int) {
            guard depth > 0,
                  let entries = try? fm.contentsOfDirectory(
                      at: dir,
                      includingPropertiesForKeys: [.isDirectoryKey]
                  ) else { return }
            for entry in entries {
                let isDir = (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                if isDir {
                    scan(entry, allowRenamed: allowRenamed, depth: depth - 1)
                } else {
                    add(entry, allowRenamed: allowRenamed)
                }
            }
        }

        let home = fm.homeDirectoryForCurrentUser
        scan(home.appendingPathComponent("Downloads", isDirectory: true), allowRenamed: false, depth: 1)
        scan(home.appendingPathComponent("Desktop", isDirectory: true), allowRenamed: false, depth: 1)

        // GhostMirror.bak location is not fixed — resolve alongside the app
        // data base and the home directory. Renamed backups are allowed here
        // (still checksum-verified against the official image).
        let appDataBase = VMPaths.appSupport.deletingLastPathComponent()
        for base in [appDataBase, home] {
            scan(base.appendingPathComponent("GhostMirror.bak", isDirectory: true), allowRenamed: true, depth: 2)
        }

        scan(
            appDataBase.appendingPathComponent("EaseMirror/ISOs", isDirectory: true),
            allowRenamed: false,
            depth: 1
        )

        // Exact official file name first, then newest version, renamed backups last.
        return results.sorted { a, b in
            let aExact = a.url.lastPathComponent == officialName
            let bExact = b.url.lastPathComponent == officialName
            if aExact != bExact { return aExact }
            if a.strictNameMatch != b.strictNameMatch { return a.strictNameMatch }
            return versionComponents(b.url.lastPathComponent)
                .lexicographicallyPrecedes(versionComponents(a.url.lastPathComponent))
        }
    }

    // MARK: - Filters

    /// Matches ubuntu-<version>-desktop-arm64.iso (e.g. ubuntu-24.04.4-desktop-arm64.iso).
    static func isStrictUbuntuISOName(_ name: String) -> Bool {
        let lower = name.lowercased()
        guard lower.hasPrefix("ubuntu-"), lower.hasSuffix("-desktop-arm64.iso") else { return false }
        let version = lower
            .dropFirst("ubuntu-".count)
            .dropLast("-desktop-arm64.iso".count)
        return !version.isEmpty && version.allSatisfy { $0.isNumber || $0 == "." }
    }

    /// Loose match for backups the user renamed (e.g. ubuntu.iso.bak). Only
    /// consulted inside GhostMirror.bak, and only adopted after the checksum
    /// proves the content is the official image.
    private static func looksLikeRenamedUbuntuISO(_ name: String) -> Bool {
        let lower = name.lowercased()
        return lower.contains("ubuntu") && lower.contains(".iso")
    }

    private static func isPlausibleSize(_ url: URL) -> Bool {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? Int64 else { return false }
        return size >= minimumISOBytes
    }

    private static func versionComponents(_ name: String) -> [Int] {
        let lower = name.lowercased()
        guard lower.hasPrefix("ubuntu-"), let dash = lower.dropFirst("ubuntu-".count).firstIndex(of: "-") else {
            return []
        }
        let version = lower.dropFirst("ubuntu-".count)[..<dash]
        return version.split(separator: ".").compactMap { Int($0) }
    }
}
