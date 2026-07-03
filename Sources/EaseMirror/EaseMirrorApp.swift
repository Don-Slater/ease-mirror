import SwiftUI

@main
struct EaseMirrorApp: App {
    @StateObject private var appModel = AppModel()

    var body: some Scene {
        WindowGroup("Ghost Mirror") {
            ContentView()
                .environmentObject(appModel)
                .frame(minWidth: 720, minHeight: 520)
        }
        .defaultSize(width: 960, height: 640)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New mirror…") {
                    appModel.showCreateWizard = true
                }
                .keyboardShortcut("n", modifiers: [.command])
            }
            CommandMenu("Ghost Mirror") {
                Button("Help…") { appModel.showInstructions = true }
                Divider()
                Button("Repair EFI Boot…") { appModel.repairSelectedMirror() }
                Button("Reset & Install Ubuntu…") {
                    Task { await appModel.resetInstallAndStart() }
                }
            }
        }
    }
}
