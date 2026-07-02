import Combine
import GhostMirrorCore
import Foundation

@MainActor
final class AppModel: ObservableObject {
    @Published var mirrors: [VMDefinition] = []
    @Published var selectedID: UUID?
    @Published var showCreateWizard = false
    @Published var statusMessage = "Ready"
    @Published var isoReady = GhostCloudBridge.isoExists()
    @Published var isoSearching = false
    @Published var isoDownloading = false
    @Published var isoProgress: Double = 0
    @Published var showBootError = false
    @Published var bootErrorMessage = ""
    @Published var showInstructions = false

    let engine = LinuxVMEngine()
    private let clipboardBridge = ClipboardBridge()
    @Published var clipboardBridgeActive = false
    private var bootRepairAttemptedForVM: UUID?

    var clipboardLinuxReady: Bool { clipboardBridge.linuxSideReady }

    init() {
        refresh()
        wireGuestShareQuietly()
        runBootCheck()
        if !isoReady {
            Task { await adoptLocalISOIfAvailable(autoTriggered: true) }
        }
        clipboardBridge.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        engine.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        engine.$state
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                self?.handleEngineStateChange(state)
            }
            .store(in: &cancellables)
        engine.$bootStalled
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] stalled in
                guard let self, stalled else { return }
                self.statusMessage = "Boot slow or stuck — try Reset & Install Ubuntu from the menu"
            }
            .store(in: &cancellables)
    }

    var selectedMirror: VMDefinition? {
        guard let selectedID else { return nil }
        return mirrors.first { $0.id == selectedID }
    }

    func refresh() {
        mirrors = VMStore.shared.all()
        isoReady = GhostCloudBridge.isoExists()
        if selectedID == nil {
            selectedID = mirrors.first?.id
        }
        wireGuestShareQuietly()
    }

    private func wireGuestShareQuietly() {
        try? GhostCloudBridge.wireShareFolderForGuest()
    }

    func runBootCheck() {
        guard let vm = mirrors.first else {
            statusMessage = "Ready — create your first mirror"
            return
        }
        let mode: VMRunMode = vm.installed
            ? .run
            : .install(isoURL: VMPaths.defaultUbuntuISO)
        let preflight = VMStability.preflight(vm: vm, mode: mode)
        if preflight.allOK {
            if vm.installed {
                statusMessage = "Ready — click Start"
            } else {
                statusMessage = "Ready — click Install Ubuntu"
            }
        } else {
            let failed = preflight.diagnostics.filter { !$0.ok }.map(\.name).joined(separator: ", ")
            statusMessage = "Fix before boot: \(failed)"
        }
    }

    func createMirror(name: String, memoryGB: Int, diskGB: Int) {
        do {
            let iso = GhostCloudBridge.isoExists() ? VMPaths.defaultUbuntuISO.path : nil
            let vm = try VMStore.shared.create(
                name: name,
                cpuCount: VMStability.recommendedCPUCount(),
                memoryGB: memoryGB,
                diskGB: diskGB,
                isoPath: iso
            )
            try GhostCloudBridge.wireShareFolderForGuest()
            selectedID = vm.id
            refresh()
            statusMessage = "Created mirror \"\(name)\""
            showCreateWizard = false
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func startUbuntu() async {
        if mirrors.isEmpty {
            createMirror(name: "Ghost Mirror", memoryGB: VMStability.recommendedMemoryGB(), diskGB: 32)
            refresh()
        }
        guard let vm = selectedMirror ?? mirrors.first else {
            statusMessage = "Could not create Ubuntu mirror"
            return
        }
        if selectedID == nil {
            selectedID = vm.id
        }
        if !vm.installed {
            let isoAvailable = GhostCloudBridge.isoExists() ||
                (vm.isoPath.map { FileManager.default.fileExists(atPath: $0) } ?? false)
            if !isoAvailable {
                if isoSearching {
                    statusMessage = "Searching this Mac for an Ubuntu ISO — one moment…"
                    return
                }
                if !(await adoptLocalISOIfAvailable()) {
                    statusMessage = "Downloading Ubuntu ISO…"
                    downloadISO()
                    return
                }
                // Adopted and verified — fall through and start as if the ISO was present.
            }
        }
        await start(vm)
    }

    var ubuntuRunning: Bool {
        engine.isRunning || engine.showsDisplay
    }

    var ubuntuStarting: Bool {
        if case .starting = engine.state { return true }
        return false
    }

    func start(_ vm: VMDefinition) async {
        do {
            showBootError = false
            try GhostCloudBridge.wireShareFolderForGuest()
            let mode: VMRunMode
            if vm.installed {
                mode = .run
            } else if let isoPath = vm.isoPath ?? (GhostCloudBridge.isoExists() ? VMPaths.defaultUbuntuISO.path : nil) {
                mode = .install(isoURL: URL(fileURLWithPath: isoPath))
            } else {
                statusMessage = "Download Ubuntu ISO first"
                return
            }

            let preflight = VMStability.preflight(vm: vm, mode: mode)
            if !preflight.allOK {
                let failed = preflight.diagnostics.filter { !$0.ok }.map(\.detail).joined(separator: "; ")
                statusMessage = "Preflight failed: \(failed)"
                return
            }

            statusMessage = vm.installed
                ? "Booting Ubuntu…"
                : "Loading Ubuntu installer — first boot can take 2–3 minutes"

            do {
                try await engine.start(vm: vm, mode: mode)
                bootRepairAttemptedForVM = nil
                if vm.installed {
                    clipboardBridge.start()
                    clipboardBridgeActive = true
                    statusMessage = "Running — Ubuntu is ready"
                } else {
                    clipboardBridge.stop()
                    clipboardBridgeActive = false
                    statusMessage = "Install in progress — Mark Installed only after Ubuntu desktop appears"
                }
            } catch {
                clipboardBridge.stop()
                clipboardBridgeActive = false
                if vm.installed, bootRepairAttemptedForVM != vm.id {
                    bootRepairAttemptedForVM = vm.id
                    _ = try? VMStability.repairEFI(for: vm.id)
                    statusMessage = "Boot hiccup — repaired boot settings. Starting again…"
                    try await Task.sleep(nanoseconds: 800_000_000)
                    try await engine.start(vm: vm, mode: mode)
                    clipboardBridge.start()
                    clipboardBridgeActive = true
                    statusMessage = "Running — Ubuntu is ready"
                    return
                }
                throw error
            }
        } catch {
            clipboardBridge.stop()
            clipboardBridgeActive = false
            statusMessage = error.localizedDescription
            bootErrorMessage = error.localizedDescription
            showBootError = true
        }
    }

    func stop() async {
        clipboardBridge.stop()
        clipboardBridgeActive = false
        await engine.stop()
        statusMessage = "Stopped"
    }

    func repairSelectedMirror() {
        guard let vm = selectedMirror else { return }
        do {
            let msg = try VMStability.repairInstallBoot(for: vm.id)
            statusMessage = msg
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func resetInstallSelectedMirror() async {
        guard let vm = selectedMirror ?? mirrors.first else { return }
        if engine.activeVMID == vm.id {
            await stop()
        }
        do {
            try VMStore.shared.resetInstall(id: vm.id)
            refresh()
            statusMessage = "Reset — click Install Ubuntu to run the installer from ISO"
            showBootError = false
        } catch {
            statusMessage = error.localizedDescription
            bootErrorMessage = error.localizedDescription
            showBootError = true
        }
    }

    func resetInstallAndStart() async {
        await resetInstallSelectedMirror()
        guard let vm = selectedMirror ?? mirrors.first else { return }
        await start(vm)
    }

    func markInstalled() {
        guard let vm = selectedMirror else { return }
        do {
            try VMStore.shared.markInstalled(id: vm.id)
            wireGuestShareQuietly()
            refresh()
            statusMessage = "Installed — Stop, then Start to boot Ubuntu"
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    /// Pre-download step: looks for an Ubuntu ISO already on this Mac
    /// (Downloads, Desktop, GhostMirror.bak, legacy folder) and adopts it so
    /// first run can skip the multi-GB download. Only checksum-verified files
    /// are ever adopted; returns false so the caller falls back to downloadISO().
    @discardableResult
    func adoptLocalISOIfAvailable(autoTriggered: Bool = false) async -> Bool {
        let vmISOExists = selectedMirror?.isoPath
            .map { FileManager.default.fileExists(atPath: $0) } ?? false
        if GhostCloudBridge.isoExists() || vmISOExists {
            isoReady = GhostCloudBridge.isoExists()
            return true
        }
        guard !isoSearching else { return false }
        isoSearching = true
        statusMessage = "Searching this Mac for an Ubuntu ISO…"
        let source = await LocalISOFinder.findAndAdopt()
        isoSearching = false
        if let source {
            isoReady = true
            refresh()
            statusMessage = "Found existing Ubuntu ISO — verified"
            NSLog("GhostMirror: adopted verified local ISO from %@", source.path)
            return true
        }
        if autoTriggered {
            runBootCheck()
        }
        return false
    }

    func downloadISO() {
        guard !isoDownloading else { return }
        isoDownloading = true
        isoProgress = 0
        statusMessage = "Downloading Ubuntu 24.04 ARM64…"

        let task = GhostCloudBridge.downloadISO { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                self.isoDownloading = false
                switch result {
                case let .failure(error):
                    self.statusMessage = error.localizedDescription
                case let .success(temp):
                    do {
                        try VMPaths.ensureLayout()
                        if FileManager.default.fileExists(atPath: VMPaths.defaultUbuntuISO.path) {
                            try FileManager.default.removeItem(at: VMPaths.defaultUbuntuISO)
                        }
                        try FileManager.default.moveItem(at: temp, to: VMPaths.defaultUbuntuISO)
                        self.isoReady = true
                        self.statusMessage = "Ubuntu ISO ready"
                        self.refresh()
                    } catch {
                        self.statusMessage = error.localizedDescription
                    }
                }
            }
        }
        task.progress.publisher(for: \.fractionCompleted)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] value in
                self?.isoProgress = value
            }
            .store(in: &cancellables)

        task.resume()
    }

    private func handleEngineStateChange(_ state: LinuxVMEngine.State) {
        switch state {
        case .failed(let message):
            clipboardBridge.stop()
            clipboardBridgeActive = false
            statusMessage = message
            bootErrorMessage = message
            showBootError = true
        case .stopped:
            clipboardBridge.stop()
            clipboardBridgeActive = false
            statusMessage = "Stopped"
        case .starting, .running, .idle:
            break
        }
    }

    private var cancellables = Set<AnyCancellable>()
}
