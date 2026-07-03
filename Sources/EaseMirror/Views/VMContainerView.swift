import GhostMirrorCore
import SwiftUI
import Virtualization

@available(macOS 13, *)
final class ManagedVMView: VZVirtualMachineView {
    var onWindowAttach: (() -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        // View is now in a real window — safe to start the VM.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard self?.window != nil else { return }
            self?.onWindowAttach?()
            self?.onWindowAttach = nil
        }
    }
}

@available(macOS 13, *)
struct VMContainerView: NSViewRepresentable {
    let virtualMachine: VZVirtualMachine
    let engine: LinuxVMEngine

    func makeNSView(context: Context) -> ManagedVMView {
        let view = ManagedVMView()
        view.capturesSystemKeys = true
        view.virtualMachine = virtualMachine
        view.onWindowAttach = { [weak engine] in
            engine?.commitStartIfNeeded()
        }
        return view
    }

    func updateNSView(_ nsView: ManagedVMView, context: Context) {
        if nsView.virtualMachine !== virtualMachine {
            nsView.virtualMachine = virtualMachine
            nsView.onWindowAttach = { [weak engine] in
                engine?.commitStartIfNeeded()
            }
        }
    }
}
