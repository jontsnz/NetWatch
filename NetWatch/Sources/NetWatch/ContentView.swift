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
    var isLoading: Bool = false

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
            if isLoading {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Measuring…")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                }
                .frame(height: 24)
            } else {
                Text(formatRate(rate))
                    .font(.system(.title2, design: .monospaced).bold())
                    .foregroundColor(color)
            }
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
                    Text("\(conn.remoteIP):\(conn.remotePort)")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundColor(.secondary)
                }
                .frame(minWidth: 120, alignment: .leading)
            } else {
                Text("\(conn.remoteIP):\(conn.remotePort)")
                    .font(.system(.caption, design: .monospaced))
                    .frame(minWidth: 120, alignment: .leading)
            }
            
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

// ── Per-app row (selectable, no inline expand) ────────────────────────────────

struct AppRow: View {
    let entry: AppTrafficEntry
    let isSelected: Bool

    var body: some View {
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
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(isSelected ? Color.accentColor.opacity(0.15) : Color(NSColor.controlBackgroundColor))
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isSelected ? Color.accentColor.opacity(0.5) : Color.clear, lineWidth: 1.5)
        )
        .contentShape(Rectangle())
    }
}

// ── App detail view (right pane) ──────────────────────────────────────────────

struct AppDetailView: View {
    let entry: AppTrafficEntry

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                // ── App header ────────────────────────────────────────────
                HStack(spacing: 10) {
                    if let icon = entry.icon {
                        Image(nsImage: icon)
                            .resizable()
                            .frame(width: 32, height: 32)
                            .cornerRadius(6)
                    } else {
                        Image(systemName: "app.fill")
                            .font(.title2)
                            .frame(width: 32, height: 32)
                            .foregroundColor(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.processName)
                            .font(.title3.bold())
                        Text("PID \(entry.pid)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        HStack(spacing: 8) {
                            Label(formatRate(entry.inRate), systemImage: "arrow.down")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(.blue)
                            Label(formatRate(entry.outRate), systemImage: "arrow.up")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(.orange)
                        }
                        Text("\(entry.totalConns) connection\(entry.totalConns == 1 ? "" : "s")")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.bottom, 4)

                Divider()

                // ── Internet connections ──────────────────────────────────
                if !entry.internetConns.isEmpty {
                    HStack {
                        Image(systemName: "globe")
                            .foregroundColor(.blue)
                            .font(.caption)
                        Text("Internet connections (\(entry.internetConns.count))")
                            .font(.caption.bold())
                            .foregroundColor(.blue)
                    }
                    .padding(.top, 4)

                    ForEach(entry.internetConns) { conn in
                        ConnectionRow(conn: conn)
                    }
                }

                // ── LAN connections ──────────────────────────────────────
                if !entry.lanConns.isEmpty {
                    HStack {
                        Image(systemName: "house.fill")
                            .foregroundColor(.green)
                            .font(.caption)
                        Text("LAN connections (\(entry.lanConns.count))")
                            .font(.caption.bold())
                            .foregroundColor(.green)
                    }
                    .padding(.top, 4)

                    ForEach(entry.lanConns) { conn in
                        ConnectionRow(conn: conn)
                    }
                }

                if entry.internetConns.isEmpty && entry.lanConns.isEmpty {
                    Text("No active connections")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding()
                }
            }
            .padding(16)
        }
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

// ── Helper to build a stable key for an AppTrafficEntry ───────────────────────

private func appKey(for entry: AppTrafficEntry) -> String {
    "\(entry.processName)-\(entry.pid)"
}

// ── Main content view ─────────────────────────────────────────────────────────

struct ContentView: View {
    @EnvironmentObject var monitor: NetworkMonitor
    @State private var selectedTab: MonitorTab = .byApp
    @State private var selectedAppKey: String? = nil
    @State private var splitFraction: CGFloat = 0.5

    var ts: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f.string(from: monitor.lastUpdated)
    }

    /// The currently selected app entry (if still present in the list).
    private var selectedEntry: AppTrafficEntry? {
        guard let key = selectedAppKey else { return nil }
        return monitor.appEntries.first { appKey(for: $0) == key }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // ── Top section (header + cards + gauge + tab picker) ─────────
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {

                    // ── Header ────────────────────────────────────────────
                    HStack {
                        Image(systemName: "network")
                            .font(.title2)
                            .foregroundColor(.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("NetWatch")
                                .font(.title2.bold())
                            if monitor.isInitialLoad {
                                HStack(spacing: 4) {
                                    ProgressView()
                                        .controlSize(.small)
                                    Text("Gathering initial data…")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            } else {
                                Text("All interfaces · Updated \(ts)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        Spacer()
                        if monitor.isInitialLoad {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Circle()
                                .fill(Color.green)
                                .frame(width: 8, height: 8)
                                .overlay(
                                    Circle()
                                        .stroke(Color.green.opacity(0.4), lineWidth: 4)
                                )
                        }
                    }
                    .padding(.bottom, 4)

                    // ── Bandwidth cards ───────────────────────────────────
                    HStack(spacing: 12) {
                        BandwidthCard(
                            title: "Download",
                            rate: monitor.bandwidth.inRate,
                            history: monitor.inHistory,
                            color: .blue,
                            icon: "arrow.down.circle.fill",
                            isLoading: monitor.isInitialLoad
                        )
                        BandwidthCard(
                            title: "Upload",
                            rate: monitor.bandwidth.outRate,
                            history: monitor.outHistory,
                            color: .orange,
                            icon: "arrow.up.circle.fill",
                            isLoading: monitor.isInitialLoad
                        )
                        BandwidthCard(
                            title: "Total",
                            rate: monitor.bandwidth.inRate + monitor.bandwidth.outRate,
                            history: zip(monitor.inHistory, monitor.outHistory).map(+),
                            color: .purple,
                            icon: "arrow.up.arrow.down.circle.fill",
                            isLoading: monitor.isInitialLoad
                        )
                    }

                    // ── Traffic share ─────────────────────────────────────
                    TrafficGauge(
                        internetCount: monitor.internetConns.count,
                        lanCount: monitor.lanConns.count
                    )
                }
                .padding(16)
            }
            .frame(maxHeight: 260)

            Divider()

            // ── Tab picker ───────────────────────────────────────────────
            Picker("View", selection: $selectedTab) {
                ForEach(MonitorTab.allCases, id: \.self) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            // ── Tab content (bottom half) ────────────────────────────────
            switch selectedTab {

            case .byApp:
                byAppSplitView

            case .byCategory:
                ScrollView {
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
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                }
            }
        }
        .frame(minWidth: 700, minHeight: 640)
    }

    // ── By-App split view: list on left, detail on right ─────────────────

    @ViewBuilder
    private var byAppSplitView: some View {
        if monitor.isInitialLoad {
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.regular)
                Text("Discovering network connections…")
                    .font(.callout)
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .padding()
        } else if monitor.appEntries.isEmpty {
            Text("No active connections")
                .font(.caption)
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .padding()
        } else {
            GeometryReader { geo in
                let dividerWidth: CGFloat = 8
                let available = geo.size.width - dividerWidth
                let leftWidth = max(0, available * splitFraction)
                let rightWidth = max(0, available * (1 - splitFraction))

                HStack(spacing: 0) {
                    // ── Left pane: app list ──────────────────────────────
                    ScrollView {
                        VStack(spacing: 6) {
                            HStack {
                                Text("Apps (\(monitor.appEntries.count))")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Spacer()
                                Text("Select to view connections")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                            .padding(.horizontal, 4)

                            ForEach(monitor.appEntries) { entry in
                                AppRow(
                                    entry: entry,
                                    isSelected: selectedAppKey == appKey(for: entry)
                                )
                                .onTapGesture {
                                    withAnimation(.easeInOut(duration: 0.15)) {
                                        let key = appKey(for: entry)
                                        if selectedAppKey == key {
                                            selectedAppKey = nil
                                        } else {
                                            selectedAppKey = key
                                        }
                                    }
                                }
                            }
                        }
                        .padding(12)
                    }
                    .frame(width: leftWidth)
                    .clipped()

                    // ── Draggable divider ────────────────────────────────
                    Color(NSColor.separatorColor)
                        .frame(width: dividerWidth)
                        .overlay(
                            Rectangle()
                                .fill(Color(NSColor.separatorColor))
                                .frame(width: 1)
                        )
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(coordinateSpace: .named("splitContainer"))
                                .onChanged { value in
                                    let fraction = (value.location.x - dividerWidth / 2) / available
                                    splitFraction = min(max(fraction, 0.2), 0.8)
                                }
                        )
                        .onHover { hovering in
                            if hovering {
                                NSCursor.resizeLeftRight.push()
                            } else {
                                NSCursor.pop()
                            }
                        }

                    // ── Right pane: connection detail ────────────────────
                    Group {
                        if let entry = selectedEntry {
                            AppDetailView(entry: entry)
                        } else {
                            VStack(spacing: 8) {
                                Image(systemName: "sidebar.right")
                                    .font(.largeTitle)
                                    .foregroundColor(.secondary.opacity(0.5))
                                Text("Select an app to view its connections")
                                    .font(.callout)
                                    .foregroundColor(.secondary)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    .frame(width: rightWidth)
                    .clipped()
                }
                .coordinateSpace(name: "splitContainer")
            }
        }
    }
}
