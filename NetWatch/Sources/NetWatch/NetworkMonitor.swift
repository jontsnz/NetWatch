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

struct NettopProcessEntry {
    let processName: String
    let pid: Int
    var bytesIn: UInt64 = 0
    var bytesOut: UInt64 = 0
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

// ── nettop parser ─────────────────────────────────────────────────────────────
// Uses nettop to get accurate per-process bandwidth including QUIC/UDP traffic

func parseNettop() -> [NettopProcessEntry] {
    // -x = non-interactive, -P = show process lines only (not individual connections)
    // -k = columns to hide (we only want bytes_in/bytes_out)
    // -t wifi -t wired = only wifi and wired interfaces
    // -l 1 = one sample
    // -J bytes_in,bytes_out = only show these columns
    let output = shell(["nettop", "-x", "-P",
                        "-k", "state,interface,rx_dupe,rx_ooo,re-tx,rtt_avg,rcvsize,tx_win,tc_class,tc_mgt,cc_algo,P,C,R",
                        "-t", "wifi", "-t", "wired",
                        "-l", "1"])
    var entries: [NettopProcessEntry] = []

    for line in output.components(separatedBy: "\n") {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        // Skip header and empty lines
        guard !trimmed.isEmpty, !trimmed.hasPrefix("time") else { continue }

        // nettop output format (space-separated, process name may contain spaces):
        // "timestamp processName.PID                    bytes_in       bytes_out ..."
        // Process lines have the process name starting right after the timestamp
        // Connection sub-lines start with whitespace and a protocol prefix (tcp4, udp4, etc.)
        
        // Skip connection sub-lines (they start with whitespace + protocol)
        if trimmed.hasPrefix("tcp") || trimmed.hasPrefix("udp") { continue }
        
        let parts = trimmed.split(separator: " ", omittingEmptySubsequences: true)
        // Need at least: timestamp, processName.PID, bytes_in, bytes_out
        guard parts.count >= 4 else { continue }
        
        // Last two columns are bytes_in and bytes_out
        guard let bytesIn = UInt64(parts[parts.count - 2]),
              let bytesOut = UInt64(parts[parts.count - 1]) else { continue }
        
        // Skip the "W" and "arch" columns if present (they appear after bytes)
        // Actually, bytes_in and bytes_out are the last numeric columns
        // The process identifier is everything between timestamp and the byte counts
        // Format: "timestamp processName.PID    bytes_in    bytes_out"
        
        // Extract process name and PID from the identifier
        // The identifier looks like "Brave Browser H.2058" (name.PID)
        // We need to find the last dot followed by digits
        let timestamp = String(parts[0])
        _ = timestamp // consumed
        
        // Reconstruct the process identifier (everything between timestamp and last 2 numeric cols)
        // Find the process identifier by joining parts between index 1 and (count-2)
        let procParts = parts[1..<(parts.count - 2)]
        let procIdentifier = procParts.joined(separator: " ")
        
        // Split "ProcessName.PID" on last dot
        guard let lastDot = procIdentifier.lastIndex(of: ".") else { continue }
        let name = String(procIdentifier[procIdentifier.startIndex..<lastDot])
        guard let pid = Int(procIdentifier[procIdentifier.index(after: lastDot)...]) else { continue }
        
        entries.append(NettopProcessEntry(
            processName: name,
            pid: pid,
            bytesIn: bytesIn,
            bytesOut: bytesOut
        ))
    }
    return entries
}

// ── NetworkMonitor (ObservableObject) ─────────────────────────────────────────

@MainActor
final class NetworkMonitor: ObservableObject {

    // Published state
    @Published var isInitialLoad: Bool = true
    @Published var bandwidth = BandwidthSnapshot(inRate: 0, outRate: 0, elapsed: 2)
    @Published var connections: [Connection] = []
    @Published var internetConns: [Connection] = []
    @Published var lanConns: [Connection] = []
    @Published var internetIPs: [String] = []
    @Published var lanIPs: [String] = []
    @Published var appEntries: [AppTrafficEntry] = []   // per-app bandwidth
    @Published var lastUpdated = Date()

    // History for sparkline (last 60 samples)
    @Published var inHistory:  [Double] = Array(repeating: 0, count: 60)
    @Published var outHistory: [Double] = Array(repeating: 0, count: 60)

    private var prevSample: InterfaceSample? = nil
    private var prevTime: Date = Date()
    private var timer: AnyCancellable?
    private let interval: TimeInterval = 2
    
    // Per-process bandwidth tracking (using nettop cumulative bytes)
    private var prevProcessBytes: [String: (in: UInt64, out: UInt64)] = [:]

    init() {
        prevSample = nil
        prevTime   = Date()
        // Gather initial sample on a background thread to avoid blocking the main run loop
        Task {
            let (sample, nettopEntries) = await Task.detached {
                let s = NetworkMonitor.readAllIfacesSampleSync()
                let n = parseNettop()
                return (s, n)
            }.value
            self.prevSample = sample
            self.prevTime = Date()
            // Seed nettop baseline so first refresh shows deltas
            for entry in nettopEntries {
                let nettopKey = "nettop-\(entry.pid)"
                self.prevProcessBytes[nettopKey] = (in: entry.bytesIn, out: entry.bytesOut)
            }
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
        // Run blocking shell commands off the main thread
        let (curr, lsofEntries, rawConns, nettopEntries) = await Task.detached {
            let sample  = NetworkMonitor.readAllIfacesSampleSync()
            let lsof    = parseLsof()
            let conns   = NetworkMonitor.readConnectionsSync()
            let nettop  = parseNettop()
            return (sample, lsof, conns, nettop)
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

        // ── Build per-app entries using nettop for accurate bandwidth ──────────
        // nettop captures ALL traffic per process (TCP, UDP, QUIC/HTTP3)
        // which netstat -b misses for UDP/QUIC connections
        
        // Build connection lists by PID (PID is the reliable key since process
        // names differ between lsof and nettop, e.g. "Brave " vs "Brave Browser H")
        var connsByPid: [Int: [Connection]] = [:]
        for conn in conns {
            connsByPid[conn.pid, default: []].append(conn)
        }
        
        // Build app entries from nettop data (accurate byte counts)
        var appMap: [Int: AppTrafficEntry] = [:]  // keyed by PID
        for nEntry in nettopEntries {
            let pid = nEntry.pid
            let nettopKey = "nettop-\(pid)"
            let icon = appIcon(for: nEntry.processName, pid: pid)
            let processConns = connsByPid[pid] ?? []
            
            // Calculate rate from nettop cumulative bytes
            let prev = prevProcessBytes[nettopKey]
            var inRate: Double = 0
            var outRate: Double = 0
            if let prev = prev, elapsed > 0 {
                let dIn = nEntry.bytesIn >= prev.in ? Double(nEntry.bytesIn - prev.in) : 0
                let dOut = nEntry.bytesOut >= prev.out ? Double(nEntry.bytesOut - prev.out) : 0
                inRate = dIn / elapsed
                outRate = dOut / elapsed
            }
            
            var entry = AppTrafficEntry(
                processName: nEntry.processName,
                pid:         pid,
                icon:        icon,
                connections: processConns
            )
            entry.bytesIn = nEntry.bytesIn
            entry.bytesOut = nEntry.bytesOut
            entry.inRate = inRate
            entry.outRate = outRate
            appMap[pid] = entry
            
            // Update previous bytes for next calculation
            prevProcessBytes[nettopKey] = (in: nEntry.bytesIn, out: nEntry.bytesOut)
        }
        
        // Also include processes from lsof/netstat that nettop may have missed
        // (e.g. processes with connections but no recent traffic)
        for conn in conns {
            if appMap[conn.pid] == nil {
                let icon = appIcon(for: conn.processName, pid: conn.pid)
                appMap[conn.pid] = AppTrafficEntry(
                    processName: conn.processName,
                    pid:         conn.pid,
                    icon:        icon,
                    connections: connsByPid[conn.pid] ?? []
                )
            }
        }

        // Sort by total bandwidth (in + out rate) descending
        appEntries = appMap.values.sorted {
            ($0.inRate + $0.outRate) > ($1.inRate + $1.outRate)
        }

        lastUpdated = now
        if isInitialLoad { isInitialLoad = false }
    }

    // ── netstat -ib parser: sum ALL active physical interfaces ────────────────
    // Sums bytes across all en* interfaces (WiFi, Ethernet, etc.)
    // This captures traffic regardless of which interface is active.

    nonisolated static func readAllIfacesSampleSync() -> InterfaceSample {
        let output = shell(["netstat", "-ib"])
        var totalIn: UInt64 = 0
        var totalOut: UInt64 = 0
        for line in output.components(separatedBy: "\n") {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard parts.count >= 10,
                  parts[2].hasPrefix("<Link#") else { continue }
            let ifName = String(parts[0])
            // Include physical interfaces: en0, en1, etc. and bridge interfaces
            // Skip loopback (lo*), virtual (utun*, gif*, stf*, awdl*, llw*, ap*)
            guard ifName.hasPrefix("en") || ifName.hasPrefix("bridge") else { continue }
            let ibytes = UInt64(parts[6]) ?? 0
            let obytes = UInt64(parts[9]) ?? 0
            totalIn += ibytes
            totalOut += obytes
        }
        return InterfaceSample(ibytes: totalIn, obytes: totalOut)
    }

    // ── netstat -n -b parser for connection listing ─────────────────────────────
    // Now includes both IPv4 and IPv6 connections

    nonisolated static func readConnectionsSync() -> [Connection] {
        // Run netstat without -f filter to get both inet and inet6
        let output = shell(["netstat", "-n", "-b"])
        var result: [Connection] = []
        for line in output.components(separatedBy: "\n") {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard parts.count >= 5 else { continue }
            let proto = String(parts[0]).lowercased()
            guard proto.hasPrefix("tcp") || proto.hasPrefix("udp") else { continue }

            let isIPv6 = proto.contains("6") || proto.hasSuffix("46")

            // Parse addresses based on protocol family
            let localAddr  = String(parts[3])
            let remoteAddr = String(parts[4])
            
            let localIP: String
            let localPort: String
            let remoteIP: String
            let remotePort: String
            
            if isIPv6 {
                // IPv6: addresses use dot-separated port like IPv4 in netstat
                // e.g., "fe80::10c3:5d2f:.51347" or "2001:db8::1.443"
                (localIP, localPort) = splitIPv6Dotted(localAddr)
                (remoteIP, remotePort) = splitIPv6Dotted(remoteAddr)
            } else {
                // IPv4: "1.2.3.4.port"
                (localIP, localPort) = splitDottedAddr(localAddr)
                (remoteIP, remotePort) = splitDottedAddr(remoteAddr)
            }

            guard remoteIP != "*", remoteIP != "0.0.0.0", remoteIP != "::",
                  remoteIP != "*.*" else { continue }

            // Determine state and byte count columns
            // TCP format: Proto Recv-Q Send-Q Local Foreign (state) rxbytes txbytes
            // UDP format: Proto Recv-Q Send-Q Local Foreign         rxbytes txbytes
            var state = ""
            var bytesIn: UInt64 = 0
            var bytesOut: UInt64 = 0
            
            if proto.hasPrefix("tcp") {
                // TCP has a state column
                if parts.count > 5 {
                    state = String(parts[5])
                }
                // Byte counts come after state for TCP
                if parts.count >= 8 {
                    bytesIn = UInt64(parts[6]) ?? 0
                    bytesOut = UInt64(parts[7]) ?? 0
                }
            } else {
                // UDP has no state column — bytes are at indices 5 and 6
                if parts.count >= 7 {
                    bytesIn = UInt64(parts[5]) ?? 0
                    bytesOut = UInt64(parts[6]) ?? 0
                }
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

// ── Address parsing helpers ───────────────────────────────────────────────────

/// Split IPv4 dotted address "1.2.3.4.port" → ("1.2.3.4", "port")
private func splitDottedAddr(_ s: String) -> (String, String) {
    guard let dot = s.lastIndex(of: ".") else { return (s, "0") }
    let ip   = String(s[s.startIndex..<dot])
    let port = String(s[s.index(after: dot)...])
    return (ip, port)
}

/// Split IPv6 address from netstat "fe80::1234:5678.port" → ("fe80::1234:5678", "port")
/// netstat uses dot to separate port even for IPv6
private func splitIPv6Dotted(_ s: String) -> (String, String) {
    // Find the last dot that separates the port number
    // IPv6 addresses contain colons, so the last dot before a pure numeric suffix is the separator
    guard let lastDot = s.lastIndex(of: ".") else { return (s, "0") }
    let portStr = String(s[s.index(after: lastDot)...])
    // Verify it's actually a port number
    if let _ = UInt16(portStr) {
        let ip = String(s[s.startIndex..<lastDot])
        return (ip, portStr)
    }
    return (s, "0")
}

// ── Formatting helpers ────────────────────────────────────────────────────────

func formatRate(_ bps: Double) -> String {
    if bps < 1024        { return String(format: "%.0f B/s",  bps) }
    if bps < 1024*1024   { return String(format: "%.1f KB/s", bps/1024) }
    if bps < 1024*1024*1024 { return String(format: "%.2f MB/s", bps/1024/1024) }
    return String(format: "%.2f GB/s", bps/1024/1024/1024)
}
