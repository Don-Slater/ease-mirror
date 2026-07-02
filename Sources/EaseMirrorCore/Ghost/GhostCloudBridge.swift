import Foundation

public struct GhostCloudBridge: Sendable {
    public static let benStudioRoot: URL = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("BenStudio", isDirectory: true)
    }()

    public static func scriptsRoot() -> URL {
        guard let root = ProductBuild.scriptsRoot() else {
            return benStudioRoot.appendingPathComponent("EaseMirror/scripts", isDirectory: true)
        }
        return root
    }

    public struct CommandResult: Sendable {
        public let exitCode: Int32
        public let output: String
    }

    @discardableResult
    public static func runScript(_ name: String, arguments: [String] = []) throws -> CommandResult {
        let script = scriptsRoot().appendingPathComponent(name)
        guard FileManager.default.isExecutableFile(atPath: script.path) else {
            throw EaseMirrorError.processFailed("Script not found or not executable: \(script.path)")
        }
        return try run(executable: "/bin/bash", arguments: [script.path] + arguments)
    }

    @discardableResult
    public static func run(executable: String, arguments: [String] = [], environment: [String: String]? = nil) throws -> CommandResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if let environment {
            var env = ProcessInfo.processInfo.environment
            environment.forEach { env[$0.key] = $0.value }
            process.environment = env
        }

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        try process.run()
        process.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(data: data, encoding: .utf8) ?? ""

        if process.terminationStatus != 0 {
            throw EaseMirrorError.processFailed(output.isEmpty ? "Command failed (\(process.terminationStatus))" : output)
        }

        return CommandResult(exitCode: process.terminationStatus, output: output)
    }

    public static func wireShareFolderForGuest() throws {
        try VMPaths.ensureLayout()
        let share = VMPaths.shareRoot
        let scripts = scriptsRoot()
        let fm = FileManager.default

        var scriptNames = [
            "ghost-mirror-clipboard-guest.sh",
            "download-ubuntu-iso.sh",
            "RUN-CLIPBOARD-IN-LINUX.sh",
        ]
        if ProductBuild.includesCloudStaging {
            scriptNames.append(contentsOf: [
                "wire-ghost-vault-linux.sh",
                "SETUP-GHOST-VAULT-IN-LINUX.sh",
                "install-vault-autostart.sh",
                "install-ghost-vault-local.sh",
                "wire-ghost-home.sh",
            ])
        }
        for name in scriptNames {
            let src = scripts.appendingPathComponent(name)
            let dst = share.appendingPathComponent(name)
            if fm.fileExists(atPath: src.path) {
                if fm.fileExists(atPath: dst.path) { try fm.removeItem(at: dst) }
                try fm.copyItem(at: src, to: dst)
                try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dst.path)
            }
        }

        let readme = customerShareReadme
        try readme.write(to: share.appendingPathComponent("README.txt"), atomically: true, encoding: .utf8)
    }

    private static var customerShareReadme: String {
        """
        Ghost Mirror shared folder
        ==========================
        Optional clipboard sync (inside Ubuntu after install):

          sudo bash RUN-CLIPBOARD-IN-LINUX.sh

        Ghost Mirror is a local VM only — no cloud account required.
        """
    }

    public static func isoExists() -> Bool {
        FileManager.default.fileExists(atPath: VMPaths.defaultUbuntuISO.path)
    }

    public static func downloadISO(completion: @escaping @Sendable (Result<URL, Error>) -> Void) -> URLSessionDownloadTask {
        URLSession.shared.downloadTask(with: VMPaths.ubuntuISOURL) { tempURL, _, error in
            if let error {
                completion(.failure(error))
                return
            }
            guard let tempURL else {
                completion(.failure(EaseMirrorError.processFailed("Download failed")))
                return
            }
            // URLSession reclaims its temp file as soon as this handler
            // returns, so move it to an app-owned staging path synchronously
            // BEFORE any async verification touches it.
            let staged: URL
            do {
                try VMPaths.ensureLayout()
                staged = VMPaths.isosRoot
                    .appendingPathComponent("ubuntu-download-\(UUID().uuidString).staging")
                try FileManager.default.moveItem(at: tempURL, to: staged)
            } catch {
                completion(.failure(error))
                return
            }
            Task {
                do {
                    try await ISOVerifier.verifyDownload(at: staged)
                    completion(.success(staged))
                } catch {
                    try? FileManager.default.removeItem(at: staged)
                    completion(.failure(error))
                }
            }
        }
    }
}
