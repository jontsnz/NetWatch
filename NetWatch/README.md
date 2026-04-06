# NetWatch

A native macOS network monitoring app built with SwiftUI. NetWatch provides real-time visibility into your Mac's network activity — per-app bandwidth usage, connection breakdowns (Internet vs LAN), live sparkline charts, and a menu bar widget for at-a-glance monitoring.

## Features

- **Interface bandwidth monitoring** — live download/upload rates via `netstat -ib` deltas
- **Live sparkline charts** — 60-sample rolling history for bandwidth visualisation
- **Internet vs LAN classification** — connections classified using RFC-1918 private ranges
- **Per-app attribution** — process-to-connection mapping via `lsof -i -n -P`
- **Per-app bandwidth table** — sorted by connection count with app icon resolution
- **Expandable connection lists** — drill into each app's Internet and LAN connections
- **Segmented tab picker** — view connections By App or By Category
- **Menu bar widget** — `MenuBarExtra` showing live totals with a top-5-apps popover
- **Auto-refresh** — data updates every 2 seconds

## Requirements

- **macOS 13.0** (Ventura) or later
- **Swift 5.9** or later
- **Xcode 15** or later (or a standalone Swift toolchain that includes Swift 5.9+)

## Project Structure

```
NetWatch/
├── Package.swift                          # Swift Package Manager manifest
├── FEATURES.md                            # Feature roadmap
├── README.md                              # This file
├── Resources/
│   └── AppIcon.svg                        # App icon source (SVG)
├── scripts/
│   └── package-app.sh                     # Build & package as .app bundle
└── Sources/
    └── NetWatch/
        ├── Info.plist                     # App metadata (embedded via linker flags)
        ├── AppIconGenerator.swift         # Programmatic icon for bare-binary mode
        ├── NetWatchApp.swift              # App entry point & menu bar scene
        ├── ContentView.swift              # Main window UI
        ├── MenuBarView.swift              # Menu bar popover view
        └── NetworkMonitor.swift           # Core network monitoring logic
```

## Building & Running

NetWatch is a Swift Package Manager project. All commands below should be run from the `NetWatch/` directory:

```bash
cd NetWatch
```

### Debug Mode

Debug builds include debug symbols, assertions, and no optimisations — ideal for development and troubleshooting.

**Build only:**

```bash
swift build
```

The compiled binary is placed at `.build/debug/NetWatch`.

**Build and run:**

```bash
swift run
```

This compiles (if needed) and immediately launches the app. You will see the main window and a menu bar icon appear.

### Release Mode

Release builds enable compiler optimisations (`-O`) and strip debug information, producing a smaller and faster binary suitable for distribution.

**Build only:**

```bash
swift build -c release
```

The compiled binary is placed at `.build/release/NetWatch`.

**Run the release binary directly:**

```bash
.build/release/NetWatch
```

> **Note:** Because NetWatch uses `lsof` and `netstat` to inspect network connections, you may be prompted for permissions or see limited output if not run with appropriate privileges. If connection attribution appears incomplete, try running with `sudo`:
>
> ```bash
> sudo .build/release/NetWatch
> ```

### Packaging as a macOS App

To create a proper `NetWatch.app` bundle with an app icon — launchable from Spotlight, Launchpad, and the Dock:

```bash
./scripts/package-app.sh
```

This will:
1. Build the release binary
2. Generate an `.icns` app icon from `Resources/AppIcon.svg`
3. Create `NetWatch.app` in the project directory

To also install it to `/Applications`:

```bash
./scripts/package-app.sh --install
```

Once installed, you can launch NetWatch via:
- **Spotlight** — `⌘ Space` → type "NetWatch"
- **Launchpad** — find it in the grid
- **Dock** — drag from `/Applications` to the Dock for quick access

### Clean Build

To remove all build artefacts and start fresh:

```bash
swift package clean
```

Or remove the entire build directory:

```bash
rm -rf .build
```

## How It Works

NetWatch runs two shell commands on a 2-second timer to gather network data:

1. **`netstat -ib`** — reads per-interface byte counters to compute download/upload rates by diffing successive samples.
2. **`lsof -i -n -P`** — maps open network sockets to their owning process, enabling per-app connection and bandwidth attribution.

Connections are classified as **Internet** or **LAN** based on whether the remote address falls within RFC-1918 private ranges (`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`). App icons are resolved via `NSWorkspace` for a polished, native look.

## License

This project is licensed under the [MIT License](LICENSE).
