import Darwin
import Foundation
import Virtualization

@available(macOS 13, *)
public enum VMStability: Sendable {
    public struct Diagnostic: Sendable {
        public let name: String
        public let ok: Bool
        public let detail: String
    }

    public struct Preflight: Sendable {
        public let diagnostics: [Diagnostic]
        public var allOK: Bool { diagnostics.allSatisfy(\.ok) }
    }

    /// Install: lighter CPU/RAM to avoid freeze/panic during ISO boot.
    public static let installCPUCount = 2
    public static let installMemoryGB = 2

    /// Production defaults on comfortable hosts (>16 GB). Capped automatically on smaller Macs.
    public static let productionCPUCount = 4
    public static let productionMemoryGB = 8

    public enum HostMemoryTier: Sendable {
        case compact    // ≤8 GB — same lightweight idea as Windows-in-Parallels on a small Mac
        case standard   // ≤16 GB
        case comfortable
    }

    public static func hostMemoryTier() -> HostMemoryTier {
        let hostGB = Int(hostMemoryBytes() / (1024 * 1024 * 1024))
        if hostGB <= 8 { return .compact }
        if hostGB <= 16 { return .standard }
        return .comfortable
    }

    /// Default RAM for new mirrors — tier-aware so 8 GB Macs never default to 4+ GB.
    public static func recommendedMemoryGB() -> Int {
        switch hostMemoryTier() {
        case .compact: return installMemoryGB   // 2 GB — only realistic daily budget on 8 GB Macs
        case .standard: return 6
        case .comfortable: return 8
        }
    }

    /// Upper bound shown in the New mirror stepper.
    public static func maximumConfigurableMemoryGB() -> Int {
        recommendedMemoryGB()
    }

    public static func recommendedCPUCount() -> Int {
        switch hostMemoryTier() {
        case .compact: return installCPUCount
        case .standard, .comfortable: return productionCPUCount
        }
    }

    /// Run-mode RAM after tier caps (install always uses installMemoryGB).
    public static func effectiveRunMemoryGB(for vm: VMDefinition) -> Int {
        min(vm.memoryGB, recommendedMemoryGB())
    }

    /// Run-mode CPU after tier caps.
    public static func effectiveRunCPUCount(for vm: VMDefinition) -> Int {
        let minCPU = VZVirtualMachineConfiguration.minimumAllowedCPUCount
        let maxCPU = VZVirtualMachineConfiguration.maximumAllowedCPUCount
        let requested: Int = switch hostMemoryTier() {
        case .compact: min(vm.cpuCount, 2)
        case .standard: min(max(vm.cpuCount, 2), 4)
        case .comfortable: min(max(vm.cpuCount, productionCPUCount), maxCPU)
        }
        return min(max(requested, minCPU), maxCPU)
    }

    /// Never allocate more than ~40% of host RAM — prevents silent VM start failure on 8 GB Macs.
    public static func hostMemoryBytes() -> UInt64 {
        ProcessInfo.processInfo.physicalMemory
    }

    /// Reclaimable host RAM for preflight only — never used to cap VM size.
    public static func reclaimableMemoryBytes() -> UInt64 {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size
        )
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        let pageSize = UInt64(vm_kernel_page_size)
        let pages = UInt64(stats.free_count)
            + UInt64(stats.inactive_count)
            + UInt64(stats.purgeable_count)
        return pages * pageSize
    }

    public static func safeMemoryBytes(requestedGB: Int, mode: VMRunMode) -> UInt64 {
        let minMem = VZVirtualMachineConfiguration.minimumAllowedMemorySize
        let maxMem = VZVirtualMachineConfiguration.maximumAllowedMemorySize
        let hostCap = hostMemoryBytes() * 40 / 100

        let floorGB: UInt64 = {
            switch mode {
            case .install: return 1
            case .run: return 2
            }
        }()

        let requested = UInt64(max(requestedGB, Int(floorGB))) * 1024 * 1024 * 1024
        let capped = min(requested, hostCap)
        let result = min(max(capped, minMem), maxMem)
        let oneMB: UInt64 = 1024 * 1024
        return (result / oneMB) * oneMB
    }

    public static func applyQualityProfile(
        to config: VZVirtualMachineConfiguration,
        vm: VMDefinition,
        mode: VMRunMode
    ) {
        let minCPU = VZVirtualMachineConfiguration.minimumAllowedCPUCount
        let maxCPU = VZVirtualMachineConfiguration.maximumAllowedCPUCount

        switch mode {
        case .install:
            config.cpuCount = min(max(installCPUCount, minCPU), maxCPU)
            config.memorySize = safeMemoryBytes(requestedGB: installMemoryGB, mode: mode)
        case .run:
            config.cpuCount = effectiveRunCPUCount(for: vm)
            config.memorySize = safeMemoryBytes(
                requestedGB: effectiveRunMemoryGB(for: vm),
                mode: mode
            )
        }
    }

    public static func installGraphicsSize() -> (width: Int, height: Int) {
        (1280, 720)
    }

    public static func runGraphicsSize() -> (width: Int, height: Int) {
        switch hostMemoryTier() {
        case .compact: return (1280, 720)
        case .standard, .comfortable: return (1280, 800)
        }
    }

    public static func preflight(vm: VMDefinition, mode: VMRunMode) -> Preflight {
        var items: [Diagnostic] = []

        if #available(macOS 13, *) {
            items.append(Diagnostic(
                name: "Virtualization.framework",
                ok: true,
                detail: "macOS 13+ OK"
            ))
        } else {
            items.append(Diagnostic(
                name: "Virtualization.framework",
                ok: false,
                detail: "Requires macOS 13 or later"
            ))
        }

        let hostGB = Int(hostMemoryBytes() / (1024 * 1024 * 1024))
        let tier = hostMemoryTier()
        items.append(Diagnostic(
            name: "Host RAM",
            ok: hostGB >= 8,
            detail: {
                switch tier {
                case .compact:
                    return "\(hostGB) GB Mac — light recipe: 2 GB install, \(effectiveRunMemoryGB(for: vm)) GB daily, \(effectiveRunCPUCount(for: vm)) CPUs"
                case .standard:
                    return "\(hostGB) GB — VM up to \(recommendedMemoryGB()) GB"
                case .comfortable:
                    return "\(hostGB) GB — VM up to \(recommendedMemoryGB()) GB"
                }
            }()
        ))

        let vmBytes: UInt64 = {
            switch mode {
            case .install:
                return safeMemoryBytes(requestedGB: installMemoryGB, mode: mode)
            case .run:
                return safeMemoryBytes(
                    requestedGB: effectiveRunMemoryGB(for: vm),
                    mode: mode
                )
            }
        }()
        let hostHeadroom: UInt64 = tier == .compact ? 256 * 1024 * 1024 : 384 * 1024 * 1024
        let minimum = vmBytes
        let comfortable = vmBytes + hostHeadroom
        let reclaimable = reclaimableMemoryBytes()
        // Small slack — display rounds to one decimal GB; avoid false fail at ~2.1 vs 2 GiB.
        let slack: UInt64 = 128 * 1024 * 1024
        items.append(Diagnostic(
            name: "Free RAM",
            ok: reclaimable + slack >= minimum,
            detail: {
                if reclaimable + slack < minimum {
                    return String(format: "%.1f GB reclaimable — need %.1f GB for VM; quit heavy apps or reboot", Double(reclaimable) / 1_073_741_824, Double(minimum) / 1_073_741_824)
                }
                if reclaimable < comfortable {
                    return String(format: "%.1f GB reclaimable — tight for %.1f GB VM; close browsers if boot stalls", Double(reclaimable) / 1_073_741_824, Double(vmBytes) / 1_073_741_824)
                }
                return String(format: "%.1f GB reclaimable (VM needs %.1f GB)", Double(reclaimable) / 1_073_741_824, Double(vmBytes) / 1_073_741_824)
            }()
        ))

        let diskURL = VMPaths.diskURL(id: vm.id)
        if FileManager.default.fileExists(atPath: diskURL.path) {
            let size = (try? FileManager.default.attributesOfItem(atPath: diskURL.path)[.size] as? Int64) ?? 0
            items.append(Diagnostic(
                name: "Virtual disk",
                ok: size > 1_000_000_000,
                detail: size > 0 ? "\(size / 1_000_000_000) GB image" : "disk.img missing or empty"
            ))
        } else {
            items.append(Diagnostic(name: "Virtual disk", ok: false, detail: "disk.img not found"))
        }

        if case let .install(isoURL) = mode {
            let isoPath = isoURL.path
            if FileManager.default.fileExists(atPath: isoPath) {
                let size = (try? FileManager.default.attributesOfItem(atPath: isoPath)[.size] as? Int64) ?? 0
                let ok = size > 2_500_000_000
                items.append(Diagnostic(
                    name: "Ubuntu ISO",
                    ok: ok,
                    detail: ok ? "ISO present (\(size / 1_000_000_000) GB)" : "ISO too small — re-download"
                ))
            } else {
                items.append(Diagnostic(name: "Ubuntu ISO", ok: false, detail: "ISO missing"))
            }
            items.append(Diagnostic(
                name: "Install safety",
                ok: !vm.installed,
                detail: vm.installed
                    ? "Already installed — use Start without ISO"
                    : "Install mode — no share folder (prevents kernel panic)"
            ))
        }

        if vm.installed {
            items.append(Diagnostic(
                name: "Boot mode",
                ok: true,
                detail: "Run from disk — share folder enabled after Mark Installed"
            ))
        }

        let efi = VMPaths.efiStoreURL(id: vm.id)
        if FileManager.default.fileExists(atPath: efi.path) {
            items.append(Diagnostic(name: "EFI store", ok: true, detail: "Present"))
        } else {
            items.append(Diagnostic(name: "EFI store", ok: true, detail: "Will be created on first boot"))
        }

        return Preflight(diagnostics: items)
    }

    /// Reset EFI boot entries after kernel panic / bad boot loop. Keeps disk intact.
    public static func repairEFI(for vmID: UUID) throws -> URL {
        let efiURL = VMPaths.efiStoreURL(id: vmID)
        let fm = FileManager.default
        guard fm.fileExists(atPath: efiURL.path) else {
            return efiURL
        }
        let backup = efiURL.deletingLastPathComponent()
            .appendingPathComponent("efi_vars.store.bak.\(Int(Date().timeIntervalSince1970))")
        try fm.copyItem(at: efiURL, to: backup)
        try fm.removeItem(at: efiURL)
        return backup
    }

    /// Full local recovery after kernel panic during install.
    public static func repairInstallBoot(for vmID: UUID) throws -> String {
        let backup = try repairEFI(for: vmID)
        return "EFI reset (\(backup.lastPathComponent)). Start Install again — if Ubuntu desktop already works, Mark Installed instead."
    }

    public static func formatReport(_ preflight: Preflight) -> String {
        var lines = ["Ghost Mirror local VM diagnostic:"]
        for item in preflight.diagnostics {
            let mark = item.ok ? "OK" : "FAIL"
            lines.append("  [\(mark)] \(item.name) — \(item.detail)")
        }
        lines.append(preflight.allOK ? "  → Ready to boot" : "  → Fix FAIL items before Start")
        return lines.joined(separator: "\n")
    }
}
