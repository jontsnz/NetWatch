import SwiftUI
import AppKit

// ── Sparkline chart ───────────────────────────────────────────────────────────

struct SparklineView: View {
    let data: [Double]
    let color: Color

    var body: some View {
        let maxVal = max(data.max() ?? 1, 1)
        GeometryReader { geo in
            Path { path in
                let w = geo.size.width
                let h = geo.size.height
                let step = w / Double(max(data.count - 1, 1))
                for (i, v) in data.enumerated() {
                    let x = Double(i) * step
                    let y = h - (v / maxVal) * h
                    if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                    else       { path.addLine(to: CGPoint(x: x, y: y)) }
                }
            }
            .stroke(color, lineWidth: 1.5)
        }
    }
}

// ── Bandwidth card ────────────────────────────────────────────────────────────

struct BandwidthCard: View {
    let title: String
    let rate: Double
    let history: [Double]
    let color: Color
    let icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: icon)
                    .foregroundColor(color)
                Text(title)
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
            }
            Text(formatRate(rate))
                .font(.system(.title2, design: .monospaced).bold())
                .foregroundColor(color)
            SparklineView(data: history, color: color)
                .frame(height: 36)
        }
        .padding(12)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(10)
    }
}

// ── Traffic share gauge ───────────────────────────────────────────────────────

struct TrafficGauge: View {
    let internetCount: Int
    let lanCount: Int

    var total: Int { max(internetCount + lanCount, 1) }
    var internetFrac: Double { Double(internetCount) / Double(total) }
    var lanFrac: Double { Double(lanCount) / Double(total) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Connection Share")
                .font(.caption)
                .foregroundColor(.secondary)

            GeometryReader { geo in
                HStack(spacing: 2) {
                    if internetCount > 0 {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.blue)
                            .frame(width: geo.size.width * internetFrac)
                    }
                    if lanCount > 0 {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.green)
                            .frame(width: geo.size.width * lanFrac)
                    }
                    if internetCount == 0 && lanCount == 0 {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.secondary.opacity(0.3))
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .frame(height: 14)

            HStack(spacing: 16) {
                Label("\(internetCount) Internet", systemImage: "globe")
                    .font(.caption)
                    .foregroundColor(.blue)
                Label("\(lanCount) LAN", systemImage: "house")
                    .font(.caption)
                    .foregroundColor(.green)
            }
        }
        .padding(12)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(10)
    }
}

// ── Connection row ────────────────────────────────────────────────────────────

struct ConnectionRow: View {
    let conn: Connection

    var stateColor: Color {
        switch conn.state {
        case "ESTABLISHED": return .green
        case "TIME_WAIT":   return .orange
        case "CLOSE_WAIT":  return .red
        default:            return .secondary
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(conn.proto.uppercased())
                .font(.system(.caption2, design: .monospaced))
                .foregroundColor(.secondary)
                .frame(width: 36, alignment: .leading)
            
            // Show hostname prominently if available, otherwise show IP
            if let hostname = conn.hostname {
                VStack(alignment: .leading, spacing: 0) {
                    Text(hostname)
                        .font(.system(.caption, design: .monospaced))
                        .lineLimit(1)
                    Text(conn.remoteIP)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundColor(.secondary)
                }
                .frame(minWidth: 120, alignment: .leading)
            } else {
                Text(conn.remoteIP)
                    .font(.system(.caption, design: .monospaced))
                    .frame(minWidth: 120, alignment: .leading)
            }
            
            Text(":\(conn.remotePort)")
                .font(.system(.caption2, design: .monospaced))
                .foregroundColor(.secondary)
                .frame(width: 50, alignment: .leading)
            Spacer()
            if !conn.state.isEmpty {
                Text(conn.state)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundColor(stateColor)
            }
        }
        .padding(.vertical, 2)
    }
}

// ── Per-app row ───────────────────────────────────────────────────────────────

struct AppRow: View {
    let entry: AppTrafficEntry
    let isExpanded: Bool
    let onToggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // ── Header row ────────────────────────────────────────────────────
            Button(action: { withAnimation(.easeInOut(duration: 0.2)) { onToggle() } }) {
                HStack(spacing: 10) {
                    // App icon
                    if let icon = entry.icon {
                        Image(nsImage: icon)
                            .resizable()
                            .frame(width: 24, height: 24)
                            .cornerRadius(5)
                    } else {
                        Image(systemName: "app.fill")
                            .frame(width: 24, height: 24)
                            .foregroundColor(.secondary)
                    }

                    // Process name
                    VStack(alignment: .leading, spacing: 1) {
                        Text(entry.processName)
                            .font(.system(.body, design: .default).bold())
                            .lineLimit(1)
                        Text("PID \(entry.pid)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    // Per-process bandwidth
                    VStack(alignment: .trailing, spacing: 2) {
                        HStack(spacing: 8) {
                            Label(formatRate(entry.inRate), systemImage: "arrow.down")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(.blue)
                            Label(formatRate(entry.outRate), systemImage: "arrow.up")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(.orange)
                        }
                        Text("\(entry.totalConns) conn\(entry.totalConns == 1 ? "" : "s")")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }

                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 8)
                .padding(.horizontal, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // ── Expanded connection list ───────────────────────────────────────
            if isExpanded {
                Divider()
                    .padding(.horizontal, 12)

                VStack(alignment: .leading, spacing: 0) {
                    if !entry.internetConns.isEmpty {
                        HStack {
                            Image(systemName: "globe")
                                .foregroundColor(.blue)
                                .font(.caption)
                            Text("Internet connections")
                                .font(.caption.bold())
                                .foregroundColor(.blue)
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 4)

                        ForEach(entry.internetConns.prefix(15)) { conn in
                            ConnectionRow(conn: conn)
                                .padding(.horizontal, 16)
                        }
                        if entry.internetConns.count > 15 {
                            Text("  … and \(entry.internetConns.count - 15) more")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 16)
                        }
                    }

                    if !entry.lanConns.isEmpty {
                        HStack {
                            Image(systemName: "house.fill")
                                .foregroundColor(.green)
                                .font(.caption)
                            Text("LAN connections")
                                .font(.caption.bold())
                                .foregroundColor(.green)
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 4)

                        ForEach(entry.lanConns.prefix(10)) { conn in
                            ConnectionRow(conn: conn)
                                .padding(.horizontal, 16)
                        }
                    }
                }
                .padding(.bottom, 8)
            }
        }
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(10)
    }
}

// ── IP list section ───────────────────────────────────────────────────────────

struct IPListSection: View {
    let title: String
    let icon: String
    let color: Color
    let ips: [String]
    let connections: [Connection]

    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: { withAnimation { expanded.toggle() } }) {
                HStack {
                    Image(systemName: icon)
                        .foregroundColor(color)
                    Text(title)
                        .font(.headline)
                    Spacer()
                    Text("\(connections.count) conns · \(ips.count) IPs")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 8)
            }
            .buttonStyle(.plain)

            if expanded {
                Divider()
                ForEach(connections.prefix(20)) { conn in
                    ConnectionRow(conn: conn)
                }
                if connections.count > 20 {
                    Text("… and \(connections.count - 20) more")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.top, 4)
                }
            }
        }
        .padding(12)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(10)
    }
}

// ── Tab enum ──────────────────────────────────────────────────────────────────

enum MonitorTab: String, CaseIterable {
    case byApp       = "By App"
    case byCategory  = "By Category"
}

// ── Main content view ─────────────────────────────────────────────────────────

struct ContentView: View {
    @EnvironmentObject var monitor: NetworkMonitor
    @State private var selectedTab: MonitorTab = .byApp
    @State private var expandedProcesses: Set<String> = []

    var ts: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f.string(from: monitor.lastUpdated)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {

                // ── Header ────────────────────────────────────────────────────
                HStack {
                    Image(systemName: "network")
                        .font(.title2)
                        .foregroundColor(.accentColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("NetWatch")
                            .font(.title2.bold())
                        Text("All interfaces · Updated \(ts)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Circle()
                        .fill(Color.green)
                        .frame(width: 8, height: 8)
                        .overlay(
                            Circle()
                                .stroke(Color.green.opacity(0.4), lineWidth: 4)
                        )
                }
                .padding(.bottom, 4)

                // ── Bandwidth cards ───────────────────────────────────────────
                HStack(spacing: 12) {
                    BandwidthCard(
                        title: "Download",
                        rate: monitor.bandwidth.inRate,
                        history: monitor.inHistory,
                        color: .blue,
                        icon: "arrow.down.circle.fill"
                    )
                    BandwidthCard(
                        title: "Upload",
                        rate: monitor.bandwidth.outRate,
                        history: monitor.outHistory,
                        color: .orange,
                        icon: "arrow.up.circle.fill"
                    )
                    BandwidthCard(
                        title: "Total",
                        rate: monitor.bandwidth.inRate + monitor.bandwidth.outRate,
                        history: zip(monitor.inHistory, monitor.outHistory).map(+),
                        color: .purple,
                        icon: "arrow.up.arrow.down.circle.fill"
                    )
                }

                // ── Traffic share ─────────────────────────────────────────────
                TrafficGauge(
                    internetCount: monitor.internetConns.count,
                    lanCount: monitor.lanConns.count
                )

                // ── Tab picker ────────────────────────────────────────────────
                Picker("View", selection: $selectedTab) {
                    ForEach(MonitorTab.allCases, id: \.self) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)

                // ── Tab content ───────────────────────────────────────────────
                switch selectedTab {

                case .byApp:
                    // Per-app attribution view
                    if monitor.appEntries.isEmpty {
                        Text("No active connections")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding()
                    } else {
                        VStack(spacing: 6) {
                            HStack {
                                Text("Apps with active connections (\(monitor.appEntries.count))")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Spacer()
                                Text("Tap to expand")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                            ForEach(monitor.appEntries) { entry in
                                AppRow(
                                    entry: entry,
                                    isExpanded: expandedProcesses.contains("\(entry.processName)-\(entry.pid)"),
                                    onToggle: {
                                        let key = "\(entry.processName)-\(entry.pid)"
                                        if expandedProcesses.contains(key) {
                                            expandedProcesses.remove(key)
                                        } else {
                                            expandedProcesses.insert(key)
                                        }
                                    }
                                )
                            }
                        }
                    }

                case .byCategory:
                    // Internet vs LAN breakdown
                    VStack(spacing: 8) {
                        IPListSection(
                            title: "Internet",
                            icon: "globe",
                            color: .blue,
                            ips: monitor.internetIPs,
                            connections: monitor.internetConns
                        )
                        IPListSection(
                            title: "LAN",
                            icon: "house.fill",
                            color: .green,
                            ips: monitor.lanIPs,
                            connections: monitor.lanConns
                        )
                    }
                }

                Spacer(minLength: 8)
            }
            .padding(16)
        }
        .frame(minWidth: 560, minHeight: 640)
    }
}
