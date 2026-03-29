import SwiftUI
import AppKit

@main
struct NetWatchApp: App {
    init() {
        // Ensure the app appears in the Dock even when run as a bare executable
        // (not inside a .app bundle). This sets the activation policy to "regular"
        // which gives the app a Dock icon and menu bar presence.
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        WindowGroup("NetWatch – Network Monitor") {
            ContentView()
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .newItem) { }
        }
    }
}
