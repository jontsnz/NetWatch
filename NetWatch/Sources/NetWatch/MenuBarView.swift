import SwiftUI
import AppKit

// ── Menu bar popover content ──────────────────────────────────────────────────

/// Compact popover shown when clicking the menu bar icon.
/// Displays overall bandwidth totals and the top 5 apps by bandwidth.
struct MenuBarPopoverView: View {
    @ObservedObject var monitor: NetworkMonitor

    private var topApps: [AppTrafficEntry] {
        Array(monitor.appEntries.prefix(5))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // ── Header: total bandwidth ──────────────────────────────────
            if monitor.isInitialLoad {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Measuring bandwidth…")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                    Spacer()
                }
                .padding(.bottom, 4)
            } else {
                HStack(spacing: 16) {
                    Label {
                        Text(formatRate(monitor.bandwidth.inRate))
                            .font(.system(.title3, design: .monospaced).bold())
                    } icon: {
                        Image(systemName: "arrow.down.circle.fill")
                            .foregroundColor(.blue)
                    }

                    Label {
                        Text(formatRate(monitor.bandwidth.outRate))
                            .font(.system(.title3, design: .monospaced).bold())
                    } icon: {
                        Image(systemName: "arrow.up.circle.fill")
                            .foregroundColor(.orange)
                    }

                    Spacer()
                }
                .padding(.bottom, 4)
            }

            Divider()

            // ── Top 5 apps by bandwidth ──────────────────────────────────
            if monitor.isInitialLoad {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Discovering apps…")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 8)
            } else if topApps.isEmpty {
                Text("No active connections")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 8)
            } else {
                Text("Top Apps")
                    .font(.caption)
                    .foregroundColor(.secondary)

                ForEach(topApps) { app in
                    MenuBarAppRow(app: app)
                }
            }

            Divider()

            // ── Footer: connection summary ───────────────────────────────
            HStack {
                Text("\(monitor.internetConns.count) internet · \(monitor.lanConns.count) LAN")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Spacer()
                Text("Updated \(timeAgo(monitor.lastUpdated))")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            Divider()

            // ── Actions ─────────────────────────────────────────────────
            HStack {
                Button {
                    // Bring the main window to front
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    if let window = NSApplication.shared.windows.first(where: { $0.canBecomeMain }) {
                        window.makeKeyAndOrderFront(nil)
                    }
                } label: {
                    Label("Open Netwatch", systemImage: "macwindow")
                }
                .buttonStyle(.plain)
                .font(.caption)

                Spacer()

                Button {
                    NSApplication.shared.terminate(nil)
                } label: {
                    Label("Quit Netwatch", systemImage: "power")
                }
                .buttonStyle(.plain)
                .font(.caption)
                .keyboardShortcut("q", modifiers: .command)
            }
        }
        .padding(14)
        .frame(width: 320)
    }

    private func timeAgo(_ date: Date) -> String {
        let seconds = Int(-date.timeIntervalSinceNow)
        if seconds < 5 { return "just now" }
        if seconds < 60 { return "\(seconds)s ago" }
        return "\(seconds / 60)m ago"
    }
}

// ── Single app row in the menu bar popover ────────────────────────────────────

struct MenuBarAppRow: View {
    let app: AppTrafficEntry

    var body: some View {
        HStack(spacing: 8) {
            // App icon
            if let icon = app.icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 20, height: 20)
            } else {
                Image(systemName: "app.fill")
                    .resizable()
                    .frame(width: 20, height: 20)
                    .foregroundColor(.secondary)
            }

            // App name
            Text(app.processName)
                .font(.system(.body, design: .default))
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer()

            // Bandwidth rates
            VStack(alignment: .trailing, spacing: 1) {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.down")
                        .font(.system(size: 8))
                        .foregroundColor(.blue)
                    Text(formatRate(app.inRate))
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundColor(.blue)
                }
                HStack(spacing: 3) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 8))
                        .foregroundColor(.orange)
                    Text(formatRate(app.outRate))
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundColor(.orange)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

// ── Menu bar label helper ─────────────────────────────────────────────────────

/// Builds the compact text shown in the menu bar: `↓ 1.2 MB/s  ↑ 45 KB/s`
func menuBarLabel(inRate: Double, outRate: Double) -> String {
    "↓ \(formatRate(inRate))  ↑ \(formatRate(outRate))"
}
