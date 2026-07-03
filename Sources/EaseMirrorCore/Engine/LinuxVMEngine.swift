import Combine
import Foundation
import Virtualization

@available(macOS 13, *)
@MainActor
public final class LinuxVMEngine: NSObject, ObservableObject {
    public enum State: Equatable, Sendable {
        case idle
        case starting
        case running
        case stopped
        case failed(String)
    }

    public static let bootStallWarningSeconds: UInt64 = 45
    public static let bootCommitFallbackSeconds: UInt64 = 15
    public static let bootHandshakeTimeoutSeconds: UInt64 = 90

    @Published public private(set) var state: State = .idle
    @Published public private(set) var activeVMID: UUID?
    @Published public private(set) var bootStalled = false

    public private(set) var virtualMachine: VZVirtualMachine?

    private var bootWatchTask: Task<Void, Never>?
    private var commitFallbackTask: Task<Void, Never>?
    private var handshakeTimeoutTask: Task<Void, Never>?
    private var activeBootMode: VMRunMode?
    private var armedMachine: VZVirtualMachine?
    private var startContinuation: CheckedContinuation<Void, Error>?

    public override init() {
        super.init()
    }

    public var isRunning: Bool {
        if case .running = state { return true }
        return false
    }

    public var showsDisplay: Bool {
        switch state {
        case .starting, .running:
            return virtualMachine != nil
        default:
            return false
        }
    }

    /// Build config, attach display, start VM — with fallback if SwiftUI is slow and timeout if stuck.
    /// When `headless` is true (CLI), commit start immediately instead of waiting for VMContainerView.
    public func start(vm: VMDefinition, mode: VMRunMode, headless: Bool = false) async throws {
        if isRunning {
            throw EaseMirrorError.engineBusy
        }

        if virtualMachine != nil || armedMachine != nil || startContinuation != nil {
            await forceReset()
        }

        cancelBootWatch()
        bootStalled = false
        activeBootMode = mode
        try VMPaths.ensureLayout()
        let config = try VMConfigurationFactory.makeConfiguration(
            for: vm,
            mode: mode,
            shareURL: VMPaths.shareRoot
        )
        let machine = VZVirtualMachine(configuration: config)
        machine.delegate = self

        state = .starting
        activeVMID = vm.id
        virtualMachine = machine
        armedMachine = machine

        scheduleCommitFallback()
        scheduleHandshakeTimeout()

        if headless {
            commitStartIfNeeded()
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            startContinuation = continuation
        }
    }

    /// Stage 2: called by VMContainerView once VZVirtualMachineView is in the window hierarchy.
    public func commitStartIfNeeded() {
        guard let machine = armedMachine, startContinuation != nil else { return }
        armedMachine = nil
        cancelCommitFallback()

        final class BootGate: @unchecked Sendable {
            var finished = false
        }
        let gate = BootGate()

        func finish(_ result: Result<Void, Error>) {
            Task { @MainActor in
                guard !gate.finished else { return }
                gate.finished = true
                self.cancelBootWatch()
                self.cancelHandshakeTimeout()
                let continuation = self.startContinuation
                self.startContinuation = nil
                switch result {
                case .success:
                    continuation?.resume()
                case let .failure(error):
                    continuation?.resume(throwing: error)
                }
            }
        }

        bootWatchTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: Self.bootStallWarningSeconds * 1_000_000_000)
            guard !Task.isCancelled, !gate.finished else { return }
            self.bootStalled = true
        }

        machine.start { [weak self] result in
            Task { @MainActor in
                guard let self else {
                    finish(.failure(EaseMirrorError.engineBusy))
                    return
                }
                self.bootStalled = false
                switch result {
                case .success:
                    self.state = .running
                    finish(.success(()))
                case let .failure(error):
                    self.state = .failed(error.localizedDescription)
                    self.activeVMID = nil
                    self.virtualMachine = nil
                    finish(.failure(error))
                }
            }
        }
    }

    public func stop() async {
        cancelBootWatch()
        cancelCommitFallback()
        cancelHandshakeTimeout()
        bootStalled = false
        armedMachine = nil
        activeBootMode = nil
        if let continuation = startContinuation {
            startContinuation = nil
            continuation.resume(throwing: EaseMirrorError.engineBusy)
        }

        guard let machine = virtualMachine else {
            state = .stopped
            activeVMID = nil
            return
        }

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            machine.stop { [weak self] _ in
                Task { @MainActor in
                    guard let self else {
                        continuation.resume()
                        return
                    }
                    self.state = .stopped
                    self.activeVMID = nil
                    self.virtualMachine = nil
                    continuation.resume()
                }
            }
        }
    }

    public func pause() {
        virtualMachine?.pause(completionHandler: { _ in })
    }

    public func resume() {
        virtualMachine?.resume(completionHandler: { _ in })
    }

    /// Drop a stuck start so the customer can press Start again.
    public func forceReset() async {
        cancelBootWatch()
        cancelCommitFallback()
        cancelHandshakeTimeout()
        bootStalled = false
        armedMachine = nil
        activeBootMode = nil
        if let continuation = startContinuation {
            startContinuation = nil
            continuation.resume(throwing: EaseMirrorError.engineBusy)
        }
        if let machine = virtualMachine {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                machine.stop { [weak self] _ in
                    Task { @MainActor in
                        self?.virtualMachine = nil
                        self?.activeVMID = nil
                        self?.state = .stopped
                        continuation.resume()
                    }
                }
            }
        } else {
            state = .stopped
            activeVMID = nil
        }
    }

    private func scheduleCommitFallback() {
        cancelCommitFallback()
        commitFallbackTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: Self.bootCommitFallbackSeconds * 1_000_000_000)
            guard !Task.isCancelled else { return }
            self.commitStartIfNeeded()
        }
    }

    private func handshakeTimeoutSeconds() -> UInt64 {
        if case .install = activeBootMode { return 180 }
        return Self.bootHandshakeTimeoutSeconds
    }

    private func scheduleHandshakeTimeout() {
        cancelHandshakeTimeout()
        let timeout = handshakeTimeoutSeconds()
        handshakeTimeoutTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: timeout * 1_000_000_000)
            guard !Task.isCancelled, self.startContinuation != nil else { return }
            await self.forceReset()
            self.state = .failed(EaseMirrorError.bootTimeout.localizedDescription)
            let continuation = self.startContinuation
            self.startContinuation = nil
            continuation?.resume(throwing: EaseMirrorError.bootTimeout)
        }
    }

    private func cancelBootWatch() {
        bootWatchTask?.cancel()
        bootWatchTask = nil
    }

    private func cancelCommitFallback() {
        commitFallbackTask?.cancel()
        commitFallbackTask = nil
    }

    private func cancelHandshakeTimeout() {
        handshakeTimeoutTask?.cancel()
        handshakeTimeoutTask = nil
    }
}

@available(macOS 13, *)
extension LinuxVMEngine: VZVirtualMachineDelegate {
    nonisolated public func guestDidStop(_ virtualMachine: VZVirtualMachine) {
        Task { @MainActor in
            cancelBootWatch()
            cancelCommitFallback()
            cancelHandshakeTimeout()
            bootStalled = false
            activeBootMode = nil
            state = .stopped
            activeVMID = nil
            self.virtualMachine = nil
        }
    }

    nonisolated public func virtualMachine(_ virtualMachine: VZVirtualMachine, didStopWithError error: Error) {
        Task { @MainActor in
            cancelBootWatch()
            cancelCommitFallback()
            cancelHandshakeTimeout()
            bootStalled = false
            state = .failed(error.localizedDescription)
            activeVMID = nil
            self.virtualMachine = nil
        }
    }
}
