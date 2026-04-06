import SwiftUI
import AppKit

@main
struct NetWatchApp: App {
    @StateObject private var monitor = NetworkMonitor()

    init() {
        // Ensure the app appears in the Dock even when run as a bare executable
        // (not inside a .app bundle). This sets the activation policy to "regular"
        // which gives the app a Dock icon and menu bar presence.
        NSApplication.shared.setActivationPolicy(.regular)

        // When running as a bare binary (not inside a .app bundle), macOS won't
        // have a bundle to read the icon or display name from. Set them manually.
        if Bundle.main.bundleIdentifier == nil {
            // Set the Dock icon to our programmatically-generated icon
            NSApplication.shared.applicationIconImage = AppIconGenerator.makeIcon(size: 512)

            // Set the process name so the menu bar shows "NetWatch" instead of
            // the executable name
            ProcessInfo.processInfo.processName = "NetWatch"
        }
    }

    var body: some Scene {
        WindowGroup("NetWatch – Network Monitor") {
            ContentView()
                .environmentObject(monitor)
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .newItem) { }
            CommandGroup(replacing: .appTermination) {
                Button("Quit Netwatch") {
                    NSApplication.shared.terminate(nil)
                }
                .keyboardShortcut("q", modifiers: .command)
            }
        }

        // ── Menu bar widget (macOS 13+) ──────────────────────────────────
        // Shows live bandwidth totals in the menu bar. Clicking opens a
        // popover with the top 5 apps by bandwidth.
        MenuBarExtra {
            MenuBarPopoverView(monitor: monitor)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "network")
                if monitor.isInitialLoad {
                    Text("measuring…")
                        .font(.system(.caption2, design: .monospaced))
                } else {
                    Text(menuBarLabel(
                        inRate: monitor.bandwidth.inRate,
                        outRate: monitor.bandwidth.outRate
                    ))
                    .font(.system(.caption2, design: .monospaced))
                }
            }
        }
        .menuBarExtraStyle(.window)
    }
}
