import GhostMirrorCore
import SwiftUI
import Virtualization

struct ContentView: View {
    @EnvironmentObject private var appModel: AppModel

    var body: some View {
        GlossyBlackFrame {
            Group {
                if #available(macOS 13, *), appModel.engine.showsDisplay, let machine = appModel.engine.virtualMachine {
                    vmView(machine)
                } else {
                    homeView
                }
            }
        }
        .sheet(isPresented: $appModel.showCreateWizard) {
            CreateMirrorSheet()
                .environmentObject(appModel)
        }
        .sheet(isPresented: $appModel.showInstructions) {
            DistributionInstructionsView()
        }
        .alert("Ubuntu could not start", isPresented: $appModel.showBootError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(appModel.bootErrorMessage)
        }
    }

    private var homeView: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 72)

            GhostReplicaLogoView()
                .padding(.horizontal, 18)

            Text("Linux on your Mac")
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(MirrorTheme.muted)
                .padding(.top, 18)

            Spacer(minLength: 52)

            VStack(spacing: 16) {
                HStack(spacing: 14) {
                    MirrorActionButton(title: ubuntuStartLabel, prominent: true, width: 168) {
                        Task { await appModel.startUbuntu() }
                    }
                    .disabled(appModel.ubuntuRunning || appModel.ubuntuStarting)

                    MirrorActionButton(title: "Stop", width: 96) {
                        Task { await appModel.stop() }
                    }
                    .disabled(!appModel.ubuntuRunning && !appModel.ubuntuStarting)
                }

                Button("Help") {
                    appModel.showInstructions = true
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(MirrorTheme.muted)
            }

            if appModel.ubuntuStarting {
                ProgressView()
                    .controlSize(.small)
                    .tint(MirrorTheme.linuxAccent)
                    .padding(.top, 20)
            }

            Spacer(minLength: 48)

            VStack(spacing: 8) {
                if appModel.isoDownloading {
                    HStack(spacing: 10) {
                        ProgressView(value: appModel.isoProgress)
                            .progressViewStyle(.linear)
                            .tint(MirrorTheme.linuxAccent)
                            .frame(maxWidth: 260)
                        Text("\(Int(appModel.isoProgress * 100))%")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(MirrorTheme.muted)
                    }
                }

                Text(appModel.statusMessage)
                    .font(.system(size: 11, weight: .regular, design: .monospaced))
                    .foregroundStyle(statusColor)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .truncationMode(.middle)
                    .frame(maxWidth: 480)
            }
            .padding(.bottom, 28)
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func vmView(_ machine: VZVirtualMachine) -> some View {
        VStack(spacing: 0) {
            if case .starting = appModel.engine.state {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small).tint(MirrorTheme.linuxAccent)
                    Text(appModel.engine.bootStalled
                        ? "Boot stuck — menu → Reset & Install Ubuntu"
                        : "Booting Ubuntu…")
                        .font(.caption)
                        .foregroundStyle(MirrorTheme.muted)
                }
                .padding(10)
                .frame(maxWidth: .infinity)
                .background(Color.black.opacity(0.25))
            }

            ZStack {
                Color.black
                VMContainerView(virtualMachine: machine, engine: appModel.engine)
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .frame(maxWidth: 1440, maxHeight: .infinity)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 10) {
                Text(appModel.statusMessage)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(MirrorTheme.muted)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, alignment: .center)

                HStack(spacing: 12) {
                    if let vm = appModel.selectedMirror, !vm.installed {
                        MirrorActionButton(title: "Mark Installed", prominent: true) {
                            appModel.markInstalled()
                        }
                    }
                    MirrorActionButton(title: "Stop", prominent: true, width: 96) {
                        Task { await appModel.stop() }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color.black.opacity(0.35))
        }
    }

    private var ubuntuStartLabel: String {
        if let vm = appModel.selectedMirror ?? appModel.mirrors.first {
            return vm.installed ? "Start" : "Install Ubuntu"
        }
        return "Start"
    }

    private var statusColor: Color {
        let msg = appModel.statusMessage.lowercased()
        if msg.contains("fail") || msg.contains("error") || msg.contains("fix before") {
            return Color(red: 1, green: 0.45, blue: 0.45)
        }
        return MirrorTheme.muted
    }
}

struct CreateMirrorSheet: View {
    @EnvironmentObject private var appModel: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = "Ghost Mirror"
    @State private var memoryGB = VMStability.recommendedMemoryGB()
    @State private var diskGB = 32

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("New mirror")
                .font(.title2.bold())

            TextField("Name", text: $name)
            Stepper(
                "Memory: \(memoryGB) GB",
                value: $memoryGB,
                in: 2 ... VMStability.maximumConfigurableMemoryGB(),
                step: VMStability.hostMemoryTier() == .compact ? 1 : 2
            )
            Stepper("Disk: \(diskGB) GB", value: $diskGB, in: 20...256, step: 8)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Create") {
                    appModel.createMirror(name: name, memoryGB: memoryGB, diskGB: diskGB)
                }
                .buttonStyle(.borderedProminent)
                .tint(MirrorTheme.linuxAccent)
            }
        }
        .padding(24)
        .frame(width: 420)
    }
}
