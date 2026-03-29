import Foundation
import Combine
import AppKit   // NSImage, NSWorkspace

// ── Data types ────────────────────────────────────────────────────────────────

struct Connection: Identifiable {
    let id = UUID()
    let proto: String
    let localIP: String
    let localPort: String
    let remoteIP: String
    let remotePort: String
    let state: String
    let isLAN: Bool
    // Per-app attribution
    var processName: String = "Unknown"
    var pid: Int = 0
    // Per-connection byte counts
    var bytesIn: UInt64 = 0
    var bytesOut: UInt64 = 0
    // Hostname resolution
    var hostname: String? = nil
}

struct AppTrafficEntry: Identifiable {
    let id = UUID()
    let processName: String
    let pid: Int
    var icon: NSImage?
    var connections: [Connection]
    var internetConns: [Connection] { connections.filter { !$0.isLAN } }
    var lanConns:      [Connection] { connections.filter {  $0.isLAN } }
    var totalConns:    Int          { connections.count }
    // Per-process bandwidth
    var bytesIn: UInt64 = 0
    var bytesOut: UInt64 = 0
    var inRate: Double = 0
    var outRate: Double = 0
}

struct InterfaceSample {
    let ibytes: UInt64
    let obytes: UInt64
}

struct BandwidthSnapshot {
    let inRate: Double   // bytes/sec
    let outRate: Double  // bytes/sec
    let elapsed: Double
}

// ── Private-address classifier ────────────────────────────────────────────────

private let privateRanges: [(UInt32, UInt32)] = {
    func cidr(_ base: String, _ bits: Int) -> (UInt32, UInt32) {
        let parts = base.split(separator: ".").compactMap { UInt32($0) }
        let ip = (parts[0] << 24) | (parts[1] << 16) | (parts[2] << 8) | parts[3]
        let mask = bits == 32 ? UInt32.max : ~(UInt32.max >> bits)
        return (ip & mask, mask)
    }
    return [
        cidr("10.0.0.0",   8),
        cidr("172.16.0.0", 12),
        cidr("192.168.0.0",16),
        cidr("127.0.0.0",  8),
        cidr("169.254.0.0",16),
    ]
}()

func isPrivateIP(_ ipStr: String) -> Bool {
    let parts = ipStr.split(separator: ".").compactMap { UInt32($0) }
    guard parts.count == 4 else { return false }
    let ip = (parts[0] << 24) | (parts[1] << 16) | (parts[2] << 8) | parts[3]
    return privateRanges.contains { (network, mask) in (ip & mask) == network }
}

// ── Shell helper ──────────────────────────────────────────────────────────────

func shell(_ args: [String]) -> String {
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    proc.arguments = args
    let pipe = Pipe()
    proc.standardOutput = pipe
    proc.standardError = Pipe()
    // Set termination handler BEFORE run() to avoid race conditions
    let sem = DispatchSemaphore(value: 0)
    proc.terminationHandler = { _ in sem.signal() }
    do {
        try proc.run()
    } catch {
        return ""
    }
    // Read all stdout (blocks until process closes its stdout)
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    // Wait for process to fully exit (semaphore avoids pumping the main run loop,
    // unlike waitUntilExit() which spins the run loop and crashes during SwiftUI init)
    sem.wait()
    return String(data: data, encoding: .utf8) ?? ""
}

// ── lsof parser ───────────────────────────────────────────────────────────────
// Maps (localPort, remoteIP, remotePort) → (pid, processName)

struct LsofEntry {
    let processName: String
    let pid: Int
    let localPort: String
    let remoteIP: String
    let remotePort: String
    let proto: String
}

func parseLsof() -> [LsofEntry] {
    // -i = internet sockets, -n = no hostname resolution, -P = no port names
    let output = shell(["lsof", "-i", "-n", "-P"])
    var entries: [LsofEntry] = []

    for line in output.components(separatedBy: "\n") {
        let parts = line.split(separator: " ", omittingEmptySubsequences: true)
        // Columns: COMMAND PID USER FD TYPE DEVICE SIZE/OFF NODE NAME
        // NAME looks like: 1.2.3.4:port->5.6.7.8:port (ESTABLISHED)
        //              or: *:port (LISTEN)
        guard parts.count >= 9 else { continue }

        let processName = String(parts[0])
            .replacingOccurrences(of: "\\x20", with: " ")  // lsof escapes spaces
        guard let pid = Int(parts[1]) else { continue }

        let proto = String(parts[7]).lowercased()
        guard proto.hasPrefix("tcp") || proto.hasPrefix("udp") else { continue }

        let name = String(parts[8])

        // Parse "local->remote (STATE)" or "local->remote"
        let nameClean = name.components(separatedBy: " ").first ?? name
        let sides = nameClean.components(separatedBy: "->")
        guard sides.count == 2 else { continue }

        let localSide  = sides[0]
        let remoteSide = sides[1]

        func splitAddr(_ s: String) -> (String, String) {
            // IPv4: 1.2.3.4:port  or  *:port
            // IPv6: [::1]:port
            if s.hasPrefix("[") {
                // IPv6 bracket notation
                if let bracket = s.lastIndex(of: "]"),
                   let colon  = s.index(bracket, offsetBy: 1, limitedBy: s.endIndex),
                   s[colon] == ":" {
                    let ip   = String(s[s.index(after: s.startIndex)..<bracket])
                    let port = String(s[s.index(after: colon)...])
                    return (ip, port)
                }
                return (s, "0")
            }
            // IPv4 or hostname
            if let lastColon = s.lastIndex(of: ":") {
                let ip   = String(s[s.startIndex..<lastColon])
                let port = String(s[s.index(after: lastColon)...])
                return (ip, port)
            }
            return (s, "0")
        }

        let (_,  localPort)  = splitAddr(localSide)
        let (remoteIP, remotePort) = splitAddr(remoteSide)

        guard remoteIP != "*", remoteIP != "0.0.0.0", remoteIP != "::" else { continue }

        entries.append(LsofEntry(
            processName: processName,
            pid:         pid,
            localPort:   localPort,
            remoteIP:    remoteIP,
            remotePort:  remotePort,
            proto:       proto
        ))
    }
    return entries
}

// ── App icon cache ────────────────────────────────────────────────────────────

private var iconCache: [String: NSImage] = [:]

func appIcon(for processName: String, pid: Int) -> NSImage? {
    if let cached = iconCache[processName] { return cached }

    // Try to find the running app by PID
    let apps = NSWorkspace.shared.runningApplications
    if let app = apps.first(where: { $0.processIdentifier == pid32(pid) }),
       let icon = app.icon {
        iconCache[processName] = icon
        return icon
    }

    // Fallback: search by localised name
    if let app = apps.first(where: {
        $0.localizedName?.lowercased() == processName.lowercased() ||
        $0.executableURL?.lastPathComponent.lowercased() == processName.lowercased()
    }), let icon = app.icon {
        iconCache[processName] = icon
        return icon
    }

    return nil
}

private func pid32(_ pid: Int) -> pid_t { pid_t(pid) }

// ── Hostname resolution cache ─────────────────────────────────────────────────

private var hostnameCache: [String: String] = [:]
private let hostnameQueue = DispatchQueue(label: "com.netwatch.hostname", qos: .utility)

func resolveHostname(for ip: String) -> String? {
    // Return cached result if available
    if let cached = hostnameCache[ip] {
        return cached.isEmpty ? nil : cached
    }
    
    // Resolve asynchronously on background queue
    hostnameQueue.async {
        var sin = sockaddr_in()
        sin.sin_family = sa_family_t(AF_INET)
        sin.sin_port = 0
        
        // Convert IP string to in_addr
        guard inet_pton(AF_INET, ip, &sin.sin_addr) == 1 else {
            DispatchQueue.main.async {
                hostnameCache[ip] = ""
            }
            return
        }
        
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let result = withUnsafePointer(to: &sin) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                getnameinfo(sockPtr, socklen_t(MemoryLayout<sockaddr_in>.size),
                           &host, socklen_t(host.count),
                           nil, 0, NI_NAMEREQD)
            }
        }
        
        DispatchQueue.main.async {
            if result == 0 {
                let hostname = String(cString: host)
                hostnameCache[ip] = hostname
            } else {
                hostnameCache[ip] = ""
            }
        }
    }
    
    return nil
}

// ── NetworkMonitor (ObservableObject) ─────────────────────────────────────────

@MainActor
final class NetworkMonitor: ObservableObject {

    // Published state
    @Published var bandwidth = BandwidthSnapshot(inRate: 0, outRate: 0, elapsed: 2)
    @Published var connections: [Connection] = []
    @Published var internetConns: [Connection] = []
    @Published var lanConns: [Connection] = []
    @Published var internetIPs: [String] = []
    @Published var lanIPs: [String] = []
    @Published var appEntries: [AppTrafficEntry] = []   // ← NEW: per-app
    @Published var lastUpdated = Date()

    // History for sparkline (last 60 samples)
    @Published var inHistory:  [Double] = Array(repeating: 0, count: 60)
    @Published var outHistory: [Double] = Array(repeating: 0, count: 60)

    private var prevSample: InterfaceSample? = nil
    private var prevTime: Date = Date()
    private var timer: AnyCancellable?
    private let iface = "en0"
    private let interval: TimeInterval = 2
    
    // Per-process bandwidth tracking
    private var prevProcessBytes: [String: (in: UInt64, out: UInt64)] = [:]

    init() {
        prevSample = nil
        prevTime   = Date()
        // Gather initial sample on a background thread to avoid blocking the main run loop
        Task {
            let sample = await Task.detached {
                NetworkMonitor.readIfaceSampleSync(iface: "en0")
            }.value
            self.prevSample = sample
            self.prevTime = Date()
            // Start the timer only after we have the initial sample
            self.timer = Timer.publish(every: self.interval, on: .main, in: .common)
                .autoconnect()
                .sink { [weak self] _ in
                    Task { @MainActor [weak self] in await self?.refresh() }
                }
        }
    }

    // ── Refresh ───────────────────────────────────────────────────────────────

    private func refresh() async {
        let now     = Date()
        let elapsed = now.timeIntervalSince(prevTime)
        let ifaceCopy = iface
        // Run blocking shell commands off the main thread
        let (curr, lsofEntries, rawConns) = await Task.detached {
            let sample = NetworkMonitor.readIfaceSampleSync(iface: ifaceCopy)
            let lsof   = parseLsof()
            let conns  = NetworkMonitor.readConnectionsSync()
            return (sample, lsof, conns)
        }.value

        if let prev = prevSample, elapsed > 0 {
            let dIn  = curr.ibytes >= prev.ibytes ? Double(curr.ibytes - prev.ibytes) : 0
            let dOut = curr.obytes >= prev.obytes ? Double(curr.obytes - prev.obytes) : 0
            bandwidth = BandwidthSnapshot(
                inRate:  dIn  / elapsed,
                outRate: dOut / elapsed,
                elapsed: elapsed
            )
            inHistory.append(dIn / elapsed)
            outHistory.append(dOut / elapsed)
            if inHistory.count  > 60 { inHistory.removeFirst() }
            if outHistory.count > 60 { outHistory.removeFirst() }
        }

        prevSample = curr
        prevTime   = now

        // Build lookup: (localPort, remoteIP, remotePort) → LsofEntry
        var lsofMap: [String: LsofEntry] = [:]
        for e in lsofEntries {
            let key = "\(e.localPort)-\(e.remoteIP)-\(e.remotePort)"
            lsofMap[key] = e
        }

        // ── Annotate connections with process info ──────────────────────────
        var conns = rawConns

        // Annotate each connection with process info from lsof
        for i in conns.indices {
            let key = "\(conns[i].localPort)-\(conns[i].remoteIP)-\(conns[i].remotePort)"
            if let lsof = lsofMap[key] {
                conns[i].processName = lsof.processName
                conns[i].pid         = lsof.pid
            } else {
                // Try matching just by remote IP + port (UDP may differ)
                let altKey = "\(conns[i].remoteIP)-\(conns[i].remotePort)"
                if let lsof = lsofEntries.first(where: {
                    "\($0.remoteIP)-\($0.remotePort)" == altKey
                }) {
                    conns[i].processName = lsof.processName
                    conns[i].pid         = lsof.pid
                }
            }
            
            // Resolve hostname for remote IP (async, cached)
            if let hostname = resolveHostname(for: conns[i].remoteIP) {
                conns[i].hostname = hostname
            }
        }

        connections   = conns
        internetConns = conns.filter { !$0.isLAN }
        lanConns      = conns.filter {  $0.isLAN }
        internetIPs   = Array(Set(internetConns.map { $0.remoteIP })).sorted()
        lanIPs        = Array(Set(lanConns.map      { $0.remoteIP })).sorted()

        // ── Build per-app entries ─────────────────────────────────────────────
        var appMap: [String: AppTrafficEntry] = [:]
        for conn in conns {
            let key = "\(conn.processName)-\(conn.pid)"
            if appMap[key] == nil {
                let icon = appIcon(for: conn.processName, pid: conn.pid)
                appMap[key] = AppTrafficEntry(
                    processName: conn.processName,
                    pid:         conn.pid,
                    icon:        icon,
                    connections: []
                )
            }
            appMap[key]!.connections.append(conn)
            // Aggregate bytes per process
            appMap[key]!.bytesIn += conn.bytesIn
            appMap[key]!.bytesOut += conn.bytesOut
        }

        // Calculate rates for each process
        for (key, var entry) in appMap {
            let prev = prevProcessBytes[key]
            let currIn = entry.bytesIn
            let currOut = entry.bytesOut
            
            if let prev = prev, elapsed > 0 {
                let dIn = currIn >= prev.in ? Double(currIn - prev.in) : 0
                let dOut = currOut >= prev.out ? Double(currOut - prev.out) : 0
                entry.inRate = dIn / elapsed
                entry.outRate = dOut / elapsed
            }
            
            // Update previous bytes for next calculation
            prevProcessBytes[key] = (in: currIn, out: currOut)
            appMap[key] = entry
        }

        // Sort by total bandwidth (in + out rate) descending
        appEntries = appMap.values.sorted {
            ($0.inRate + $0.outRate) > ($1.inRate + $1.outRate)
        }

        lastUpdated = now
    }

    // ── netstat -ib parser (nonisolated static so it can run off main actor) ──

    nonisolated static func readIfaceSampleSync(iface: String) -> InterfaceSample {
        let output = shell(["netstat", "-ib"])
        for line in output.components(separatedBy: "\n") {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard parts.count >= 10,
                  String(parts[0]) == iface,
                  parts[2].hasPrefix("<Link#") else { continue }
            let ibytes = UInt64(parts[6]) ?? 0
            let obytes = UInt64(parts[9]) ?? 0
            return InterfaceSample(ibytes: ibytes, obytes: obytes)
        }
        return InterfaceSample(ibytes: 0, obytes: 0)
    }

    // ── netstat -n -b -f inet parser (nonisolated static) ───────────────────────

    nonisolated static func readConnectionsSync() -> [Connection] {
        let output = shell(["netstat", "-n", "-b", "-f", "inet"])
        var result: [Connection] = []
        for line in output.components(separatedBy: "\n") {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard parts.count >= 5 else { continue }
            let proto = String(parts[0]).lowercased()
            guard proto.hasPrefix("tcp") || proto.hasPrefix("udp") else { continue }

            func splitDotted(_ s: String) -> (String, String) {
                guard let dot = s.lastIndex(of: ".") else { return (s, "0") }
                let ip   = String(s[s.startIndex..<dot])
                let port = String(s[s.index(after: dot)...])
                return (ip, port)
            }

            let (localIP,  localPort)  = splitDotted(String(parts[3]))
            let (remoteIP, remotePort) = splitDotted(String(parts[4]))

            guard remoteIP != "*", remoteIP != "0.0.0.0", remoteIP != "::" else { continue }

            let state = parts.count > 5 ? String(parts[5]) : ""
            
            // Parse byte counts if available (netstat -b output)
            // Format: Proto Recv-Q Send-Q Local Address Foreign Address (State) Bytes In Bytes Out
            var bytesIn: UInt64 = 0
            var bytesOut: UInt64 = 0
            if parts.count >= 8 {
                bytesIn = UInt64(parts[6]) ?? 0
                bytesOut = UInt64(parts[7]) ?? 0
            }
            
            result.append(Connection(
                proto:      proto,
                localIP:    localIP,
                localPort:  localPort,
                remoteIP:   remoteIP,
                remotePort: remotePort,
                state:      state,
                isLAN:      isPrivateIP(remoteIP),
                bytesIn:    bytesIn,
                bytesOut:   bytesOut
            ))
        }
        return result
    }
}

// ── Formatting helpers ────────────────────────────────────────────────────────

func formatRate(_ bps: Double) -> String {
    if bps < 1024        { return String(format: "%.0f B/s",  bps) }
    if bps < 1024*1024   { return String(format: "%.1f KB/s", bps/1024) }
    if bps < 1024*1024*1024 { return String(format: "%.2f MB/s", bps/1024/1024) }
    return String(format: "%.2f GB/s", bps/1024/1024/1024)
}
