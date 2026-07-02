import SwiftUI

struct DistributionInstructionsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GlossyBlackFrame {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Help")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(MirrorTheme.label)
                    Spacer()
                    MirrorActionButton(title: "Done", width: 82) { dismiss() }
                }
                .padding(.bottom, 16)

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        section(
                            title: "Ghost Mirror",
                            body: """
                            Apple Silicon Mac · macOS 13 or later · Ubuntu 24.04 inside the app.
                            """
                        )

                        section(
                            title: "First run",
                            body: """
                            1. Download the Ubuntu desktop image (arm64) from [ubuntu.com/download/desktop](https://ubuntu.com/download/desktop) and leave it in your Downloads folder.

                            2. Open Ghost Mirror and click Install Ubuntu. The app finds your downloaded ISO, checks it is genuine, and uses it. It also looks on your Desktop and in a GhostMirror.bak backup.

                            3. Skipped step 1? No problem — the app downloads Ubuntu for you (about 3.3 GB) with a progress bar. Every ISO is checksum-verified before use.

                            4. Wait for the Ubuntu desktop in the window, then click Mark Installed, then Stop, then Start.

                            5. Stop when you are done. Your Mac stays fast.
                            """
                        )

                        section(
                            title: "What you get",
                            body: """
                            A local Ubuntu virtual machine — start and stop from one app.
                            Files live on your Mac inside the VM disk. No account required.
                            """
                        )

                        section(
                            title: "8 GB Mac",
                            body: """
                            Ghost Mirror uses a light VM recipe on 8 GB Macs — the same idea as running a desktop VM in Parallels on a compact Mac:

                            Install and daily use: 2 GB RAM, 2 CPUs, 1280×720.

                            Before Install Ubuntu, quit heavy apps (browsers, Cursor). If the status bar says Free RAM, close a few apps or reboot, then try again.
                            """
                        )

                        section(
                            title: "If something goes wrong",
                            body: """
                            Boot stuck or Ubuntu will not start — use the Ghost Mirror menu:

                            Repair EFI Boot fixes most failed boots without losing anything.
                            Reset & Install Ubuntu wipes the VM and runs the installer again from the ISO.
                            """
                        )

                        section(
                            title: "What is not included",
                            body: """
                            No hosted cloud, no VPS, no subscription.
                            If you want a remote server, arrange that separately.
                            """
                        )

                        section(
                            title: "Accounts & App Store",
                            body: """
                            No sign-in in this app — no email, Google, or Apple account with Ease Audio.

                            Purchase is through the App Store. Everything runs locally on your Mac after that.
                            """
                        )

                        termsSection

                        Text("Ghost Mirror · July 2026")
                            .font(.system(size: 10))
                            .foregroundStyle(MirrorTheme.muted)
                            .padding(.top, 8)
                    }
                    .padding(.bottom, 12)
                }

                Divider()
                    .overlay(MirrorTheme.muted.opacity(0.35))
                    .padding(.vertical, 10)

                Text("markslater@easesoftwere.com")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(MirrorTheme.muted)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .padding(28)
        }
        .frame(width: 480, height: 560)
    }

    private var termsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Licence")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(MirrorTheme.label)
            Text(termsLegalText)
                .font(.system(size: 12))
                .foregroundStyle(MirrorTheme.muted)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var termsLegalText: String {
        """
        Ghost Mirror is licensed, not sold. One purchase per machine for personal or commercial production use on Apple Silicon Macs running macOS 13 or later.

        The software is provided as-is. You are responsible for backups of anything inside the virtual machine. Ease Audio does not operate cloud storage or accounts as part of this purchase.

        Nothing here removes your statutory rights as a consumer under UK law.
        """
    }

    private func section(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(MirrorTheme.label)
            // LocalizedStringKey so markdown links in section text are tappable.
            Text(.init(body))
                .font(.system(size: 12))
                .foregroundStyle(MirrorTheme.muted)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
