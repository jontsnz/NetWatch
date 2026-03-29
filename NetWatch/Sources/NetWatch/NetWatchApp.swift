import SwiftUI

@main
struct NetWatchApp: App {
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
