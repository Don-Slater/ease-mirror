import Darwin
import Foundation

public final class VMStore: @unchecked Sendable {
    public static let shared = VMStore()

    private let queue = DispatchQueue(label: "com.easeaudio.ghostmirror.vmstore")
    private var cache: [UUID: VMDefinition] = [:]

    private init() {
        try? VMPaths.ensureLayout()
        reload()
    }

    public func reload() {
        queue.sync {
            cache.removeAll()
            let fm = FileManager.default
            guard let entries = try? fm.contentsOfDirectory(at: VMPaths.vmsRoot, includingPropertiesForKeys: nil) else {
                return
            }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            for dir in entries where dir.hasDirectoryPath {
                let config = dir.appendingPathComponent("config.json")
                guard let data = try? Data(contentsOf: config),
                      let vm = try? decoder.decode(VMDefinition.self, from: data) else {
                    continue
                }
                cache[vm.id] = vm
            }
        }
    }

    public func all() -> [VMDefinition] {
        queue.sync {
            cache.values.sorted { $0.createdAt > $1.createdAt }
        }
    }

    public func get(id: UUID) -> VMDefinition? {
        queue.sync { cache[id] }
    }

    @discardableResult
    public func create(name: String, cpuCount: Int, memoryGB: Int, diskGB: Int, isoPath: String?) throws -> VMDefinition {
        try VMPaths.ensureLayout()
        let vm = VMDefinition(name: name, cpuCount: cpuCount, memoryGB: memoryGB, diskGB: diskGB, isoPath: isoPath)
        try persist(vm)
        try createDisk(for: vm)
        queue.sync { cache[vm.id] = vm }
        return vm
    }

    public func update(_ vm: VMDefinition) throws {
        try persist(vm)
        queue.sync { cache[vm.id] = vm }
    }

    public func delete(id: UUID) throws {
        let dir = VMPaths.vmDirectory(id: id)
        try FileManager.default.removeItem(at: dir)
        _ = queue.sync { cache.removeValue(forKey: id) }
    }

    public func markInstalled(id: UUID) throws {
        guard var vm = get(id: id) else { throw EaseMirrorError.vmNotFound(id) }
        vm.installed = true
        try update(vm)
    }

    /// Clear installed flag and reset EFI so the next Start boots the Ubuntu installer from ISO.
    public func resetInstall(id: UUID) throws {
        guard var vm = get(id: id) else { throw EaseMirrorError.vmNotFound(id) }
        vm.installed = false
        try update(vm)
        _ = try VMStability.repairEFI(for: id)
    }

    private func persist(_ vm: VMDefinition) throws {
        let dir = VMPaths.vmDirectory(id: vm.id)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(vm)
        try data.write(to: VMPaths.configURL(id: vm.id), options: .atomic)
    }

    private func createDisk(for vm: VMDefinition) throws {
        let diskURL = VMPaths.diskURL(id: vm.id)
        let fm = FileManager.default
        if fm.fileExists(atPath: diskURL.path) { return }

        guard fm.createFile(atPath: diskURL.path, contents: nil) else {
            throw EaseMirrorError.diskCreationFailed("Could not create disk file")
        }
        let fd = open(diskURL.path, O_RDWR)
        guard fd >= 0 else {
            throw EaseMirrorError.diskCreationFailed("Could not open disk file")
        }
        defer { close(fd) }
        let size = Int64(vm.diskBytes)

        // Force real block pre-allocation on APFS via F_PREALLOCATE
        var fst = fstore_t(
            fst_flags: UInt32(F_ALLOCATECONTIG),
            fst_posmode: Int32(F_PEOFPOSMODE),
            fst_offset: 0,
            fst_length: size,
            fst_bytesalloc: 0
        )
        // Try contiguous first, fall back to non-contiguous
        if fcntl(fd, F_PREALLOCATE, &fst) == -1 {
            fst.fst_flags = UInt32(F_ALLOCATEALL)
            fcntl(fd, F_PREALLOCATE, &fst)
        }

        // Set the file size
        guard ftruncate(fd, size) == 0 else {
            throw EaseMirrorError.diskCreationFailed("Could not set disk size")
        }
    }
}
