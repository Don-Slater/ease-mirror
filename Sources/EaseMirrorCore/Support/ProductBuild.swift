import Foundation

/// Release vs dev product boundaries — cloud/VPS staging is dev-only.
public enum ProductBuild: Sendable {
    #if GHOST_MIRROR_DEV
    public static let includesCloudStaging = true
    #else
    public static let includesCloudStaging = false
    #endif

    private static let benStudioRoot: URL = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("BenStudio", isDirectory: true)
    }()

    /// Bundled scripts (`Ghost Mirror.app/Contents/Resources/scripts`) first, then dev tree.
    public static func scriptsRoot() -> URL? {
        if let resource = Bundle.main.resourceURL {
            let bundled = resource.appendingPathComponent("scripts", isDirectory: true)
            if FileManager.default.fileExists(atPath: bundled.path) {
                return bundled
            }
        }
        let dev = benStudioRoot.appendingPathComponent("EaseMirror/scripts", isDirectory: true)
        if FileManager.default.fileExists(atPath: dev.path) {
            return dev
        }
        return nil
    }
}
