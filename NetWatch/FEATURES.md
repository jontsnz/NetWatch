# NetWatch — Feature Roadmap

A comprehensive list of features that could be added to the NetWatch network monitoring app.

---

## ✅ Already Implemented

| Feature | Status |
|---------|--------|
| Interface bandwidth (↓/↑ rates via `netstat -ib` deltas) | ✅ Done |
| Live sparkline charts (60-sample rolling history) | ✅ Done |
| Internet vs LAN classification (RFC-1918 private ranges) | ✅ Done |
| Connection share gauge (proportional bar) | ✅ Done |
| Per-app attribution via `lsof -i -n -P` | ✅ Done |
| Per-app bandwidth table (sorted by connection count) | ✅ Done |
| App icon resolution via `NSWorkspace` | ✅ Done |
| Expandable connection lists per app (Internet / LAN) | ✅ Done |
| Segmented tab picker (By App / By Category) | ✅ Done |
| Auto-refresh every 2 seconds | ✅ Done |
| Per-app bandwidth rates (bytes/sec per app) | ✅ Done |
| Menu bar widget (`MenuBarExtra` with live totals + top 5 apps popover) | ✅ Done |

---

## 🔥 High Priority

### 1. Reverse DNS / hostname resolution

**What:** Show `lga34s32-in-f10.1e100.net` instead of `142.250.195.234`.

**How:** Async `getnameinfo()` calls on a background queue. Cache results in a `[String: String]` dictionary. Show both hostname and IP.

**Impact:** Makes connection lists far more readable. Group by domain (e.g., all `*.1e100.net` = Google).

---

### 2. ✅ Menu bar widget

**What:** A compact `MenuBarExtra` (macOS 13+) showing live totals: `↓ 1.2 MB/s  ↑ 45 KB/s`. Clicking opens a popover with the top 5 apps by bandwidth.

**How:** SwiftUI `MenuBarExtra` scene. Share the same `NetworkMonitor` ObservableObject.

**Impact:** The most useful "always-on" view — glanceable without opening the app window.

**Status:** ✅ Implemented in `MenuBarView.swift` and `NetWatchApp.swift`.

---

### 3. ASN / organisation lookup

**What:** Map IPs to their owning organisation: "Slack is sending 400 KB/s to **Amazon AWS us-east-1**."

**How:** Embed a local MaxMind GeoLite2-City.mmdb database (free, ~70 MB). Use a Swift reader like `mmdb-swift` or a custom parser.

**Impact:** Makes raw IPs meaningful. "Why is my browser talking to Amazon?" → it's a CDN.

---

### 4. Historical charts (Swift Charts)

**What:** Replace the custom sparkline with proper `Chart` views from Swift Charts.

**How:**
```swift
Chart(monitor.inHistory.enumerated().map { (i, v) in (x: i, y: v) }, id: \.x) { point in
    AreaMark(x: .value("Time", point.x), y: .value("Rate", point.y))
        .foregroundStyle(.blue.opacity(0.3))
    LineMark(x: .value("Time", point.x), y: .value("Rate", point.y))
        .foregroundStyle(.blue)
}
```

**Options:**
- 1-minute rolling window (current)
- 1-hour history (circular buffer)
- Session total (bytes since app launched)
- Per-app history

---

## 🟡 Medium Priority

### 5. Traffic categories

**What:** Auto-classify remote IPs into categories:

| Category | Examples |
|----------|---------|
| 📺 Streaming | Netflix, YouTube, Twitch |
| 💼 Work | Slack, Zoom, Teams, GitHub |
| ☁️ Cloud sync | iCloud, Dropbox, Google Drive |
| 🔄 System updates | Apple CDN |
| 📢 Telemetry | Microsoft, Adobe analytics |
| 🎮 Gaming | Steam, Xbox Live |

**How:** Maintain a local database of known IP ranges mapped to categories. Use MaxMind GeoLite2 or a custom JSON file.

**Impact:** Pie chart breakdown: "Today: 40% streaming, 35% work, 15% cloud sync, 10% other."

---

### 6. Alerts & anomaly detection

**What:** Configurable rules delivered via `UNUserNotificationCenter`:

- "Alert if any app uploads > 10 MB/s to the internet"
- "Alert when a new app makes its first internet connection"
- "Alert if total download exceeds 1 GB in a session"

**How:**
```swift
struct AlertRule {
    let appName: String?          // nil = any app
    let threshold: Double         // bytes/sec
    let direction: Direction      // .in / .out / .either
    let destination: Destination  // .internet / .lan / .any
}
```

---

### 7. Connection security classification

**What:** Flag connections by port:

| Port | Classification |
|------|---------------|
| 443 | ✅ HTTPS (encrypted) |
| 80 | ⚠️ HTTP (plaintext) |
| 5222 | 💬 XMPP |
| 3306 | 🗄️ MySQL (unencrypted!) |
| 22 | 🔑 SSH |

**How:** Maintain a port-to-service lookup table. Highlight any unencrypted connections to the internet as a security concern.

---

### 8. Session logging & export

**What:** Record all connections with timestamps, app names, hostnames, and byte counts. Export as:

- **CSV** for spreadsheet analysis
- **JSON** for programmatic processing
- **Summary report** (PDF via `PDFKit`)

**How:**
```swift
struct SessionLog: Codable {
    let startTime: Date
    let entries: [LogEntry]
}
struct LogEntry: Codable {
    let timestamp: Date
    let appName: String
    let remoteIP: String
    let hostname: String?
    let org: String?
    let inBytes: UInt64
    let outBytes: UInt64
}
```

---

### 9. DNS query monitoring

**What:** Show DNS queries being made by each app (e.g., "Safari resolved `api.github.com`").

**How:** Parse `/var/log/system.log` or use `dnscrypt` / `dnsmon` to capture DNS queries. Alternatively, use `tcpdump port 53` on a background thread.

**Impact:** Reveals what domains each app is actually contacting, even before a TCP connection is established.

---

## 🟢 Lower Priority

### 10. Network topology map

**What:** Visual graph showing the machine, router, and all connected devices with traffic flows.

**How:** Use `arp -a` to discover LAN devices. Render with a custom SwiftUI canvas or a graph library.

---

### 11. Wi-Fi signal strength & channel info

**What:** Show RSSI, channel, noise floor, transmit rate.

**How:** Use `CoreWLAN` framework (`CWInterface`):
```swift
let iface = CWWiFiClient.shared().interface()
let rssi = iface?.rssiValue()
let channel = iface?.wlanChannel()
let transmitRate = iface?.transmitRate()
```

---

### 12. Multi-interface support

**What:** Monitor `en0` (Wi-Fi), `en1` (Ethernet), `utun0` (VPN) simultaneously.

**How:** Extend `WATCH_IFACES` to include all active interfaces. Show a tab or sidebar for each.

---

### 13. Process tree view

**What:** Show parent-child relationships between processes (e.g., `launchd` → `Safari` → `SafariWebContent`).

**How:** Use `proc_pidinfo` with `PROC_PIDLISTTHREADS` or parse `ps -ef` output.

---

### 14. Bandwidth quotas & limits

**What:** Set daily/monthly data caps per app or globally. Show progress bars and warnings.

**How:** Track cumulative bytes per app in a SQLite database. Compare against user-defined limits.

---

### 15. Dark/light theme toggle

**What:** Manual theme override (currently follows system appearance).

**How:** Add a `@AppStorage` toggle and apply `.preferredColorScheme()`.

---

### 16. Connection geolocation map

**What:** Show remote IPs on a world map with traffic indicators.

**How:** Use MaxMind GeoLite2 for lat/lon. Render with `MapKit`:
```swift
Map(coordinateRegion: $region, annotationItems: geoIPs) { ip in
    MapAnnotation(coordinate: ip.coordinate) {
        Circle().fill(.red).frame(width: 8, height: 8)
    }
}
```

---

### 17. Packet capture (PCAP export)

**What:** Capture raw packets for a selected connection and export as `.pcap` for Wireshark analysis.

**How:** Use `libpcap` (available on macOS) or run `tcpdump` with specific BPF filters.

---

### 18. Network speed test

**What:** Built-in speed test (download/upload) with history.

**How:** Download a test file from a known server and measure throughput. Use `NSURLSession` with `didReceiveData` delegate for real-time progress.

---

### 19. Notification Center widget

**What:** A small widget showing current bandwidth totals.

**How:** Create a WidgetKit extension using the same data source.

---

## Architecture for the full feature set

```mermaid
graph TD
    A[netstat -ib] -->|interface bytes| BW[BandwidthSampler]
    B[netstat -n -f inet] -->|connections| CM[ConnectionMapper]
    C[lsof -i -n -P] -->|pid + process| PA[PerAppAttributor]
    D[MaxMind GeoLite2] -->|org + country| GEO[GeoResolver]
    E[DNS getnameinfo] -->|hostname| DNS[HostnameResolver]
    F[libproc proc_pidinfo] -->|per-process bytes| PP[PerProcessSampler]

    BW --> M[NetworkMonitor ObservableObject]
    CM --> M
    PA --> M
    GEO --> M
    DNS --> M
    PP --> M

    M --> V1[BandwidthView]
    M --> V2[PerAppTable]
    M --> V3[ConnectionList]
    M --> V4[ChartView]
    M --> V5[MenuBarExtra]
    M --> V6[AlertEngine]
    M --> V7[SessionLogger]
    M --> V8[GeoMap]
```

## Implementation priority order

| Priority | Feature | Effort | Impact |
|----------|---------|--------|--------|
| 1 | Hostname resolution (async DNS) | Low | High |
| 2 | Menu bar widget | Low | High |
| 3 | ASN/org lookup (MaxMind) | Medium | Medium |
| 4 | Historical charts (Swift Charts) | Low | Medium |
| 5 | Traffic categories | Medium | Medium |
| 6 | Alerts | Medium | Medium |
| 7 | Security classification | Low | Medium |
| 8 | Session logging & export | Medium | Low |
| 9 | DNS query monitoring | Medium | Medium |
| 10 | Wi-Fi signal info | Low | Low |
| 11 | Multi-interface support | Medium | Low |
| 12 | Geolocation map | Medium | Low |
| 13 | Packet capture (PCAP) | High | Low |
| 14 | Speed test | Medium | Low |
| 15 | Notification Center widget | Medium | Low |
