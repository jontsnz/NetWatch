#!/usr/bin/env python3
"""
Network bandwidth monitor: Internet vs LAN traffic (macOS)
─────────────────────────────────────────────────────────
Uses:
  • netstat -ib   → cumulative interface byte counters (delta = rate)
  • netstat -n -f inet → active TCP/UDP connections with remote IPs
  • IP classification → private RFC-1918 = LAN, everything else = Internet

Run:  python3 net_monitor.py
Stop: Ctrl+C
"""

import subprocess
import time
import ipaddress
import re
import os
from datetime import datetime

# ── Private / LAN address ranges ──────────────────────────────────────────────
PRIVATE_NETWORKS = [
    ipaddress.ip_network("10.0.0.0/8"),
    ipaddress.ip_network("172.16.0.0/12"),
    ipaddress.ip_network("192.168.0.0/16"),
    ipaddress.ip_network("127.0.0.0/8"),
    ipaddress.ip_network("169.254.0.0/16"),
    ipaddress.ip_network("::1/128"),
    ipaddress.ip_network("fc00::/7"),
    ipaddress.ip_network("fe80::/10"),
]

WATCH_IFACES = ["en0"]   # primary interface(s) — adjust if needed
SAMPLE_SECS  = 2         # refresh interval

# ── Helpers ───────────────────────────────────────────────────────────────────

def is_private(ip_str: str) -> bool:
    try:
        addr = ipaddress.ip_address(ip_str)
        return any(addr in net for net in PRIVATE_NETWORKS)
    except ValueError:
        return False

def rate_human(bps: float) -> str:
    for unit in ("B/s", "KB/s", "MB/s", "GB/s"):
        if abs(bps) < 1024:
            return f"{bps:8.1f} {unit}"
        bps /= 1024
    return f"{bps:.1f} GB/s"

def bar(fraction: float, width: int = 20) -> str:
    filled = int(round(fraction * width))
    filled = max(0, min(width, filled))
    return "█" * filled + "░" * (width - filled)

# ── Interface stats via netstat -ib ───────────────────────────────────────────

def get_iface_stats() -> dict[str, dict]:
    """
    Returns { iface: { ibytes: int, obytes: int } } for Link-level rows only.
    """
    result = subprocess.run(
        ["netstat", "-ib"], capture_output=True, text=True
    )
    stats: dict[str, dict] = {}
    for line in result.stdout.splitlines():
        parts = line.split()
        # Header: Name Mtu Network Address Ipkts Ierrs Ibytes Opkts Oerrs Obytes Coll
        # Link rows have "<Link#N>" in the Network column (parts[2])
        if len(parts) < 10:
            continue
        if not re.match(r'<Link#\d+>', parts[2]):
            continue
        iface = parts[0]
        try:
            ibytes = int(parts[6])
            obytes = int(parts[9])
        except (ValueError, IndexError):
            continue
        # Keep only the first (Link-level) row per interface
        if iface not in stats:
            stats[iface] = {"ibytes": ibytes, "obytes": obytes}
    return stats

# ── Active connections via netstat -n -f inet ─────────────────────────────────

def get_connections() -> list[dict]:
    """
    Returns list of active TCP/UDP connections with classified remote IPs.
    """
    result = subprocess.run(
        ["netstat", "-n", "-f", "inet"],
        capture_output=True, text=True
    )
    conns = []
    for line in result.stdout.splitlines():
        parts = line.split()
        if len(parts) < 5:
            continue
        proto = parts[0].lower()
        if not proto.startswith(("tcp", "udp")):
            continue

        local_raw  = parts[3]
        remote_raw = parts[4]

        def split_dotted(addr: str):
            # macOS netstat uses dot-separated port: 1.2.3.4.port
            segs = addr.rsplit(".", 1)
            return (segs[0], segs[1]) if len(segs) == 2 else (addr, "0")

        local_ip,  local_port  = split_dotted(local_raw)
        remote_ip, remote_port = split_dotted(remote_raw)

        if remote_ip in ("*", "0.0.0.0", "::", ""):
            continue

        state = parts[5] if len(parts) > 5 else ""
        conns.append({
            "proto":       proto,
            "local_ip":    local_ip,
            "local_port":  local_port,
            "remote_ip":   remote_ip,
            "remote_port": remote_port,
            "state":       state,
            "is_lan":      is_private(remote_ip),
        })
    return conns

# ── Display ───────────────────────────────────────────────────────────────────

def clear():
    os.system("clear")

def print_monitor(
    iface_deltas: dict,
    elapsed: float,
    conns: list[dict],
):
    ts = datetime.now().strftime("%Y-%m-%d  %H:%M:%S")
    clear()

    print(f"╔══════════════════════════════════════════════════════════════╗")
    print(f"║   🖥  Network Bandwidth Monitor          {ts}   ║")
    print(f"╚══════════════════════════════════════════════════════════════╝")
    print()

    # ── Interface bandwidth ───────────────────────────────────────────────────
    print(f"  Interface Bandwidth  (sample: {elapsed:.1f}s)")
    print(f"  {'Iface':<8}  {'↓ Download':>14}  {'↑ Upload':>14}  {'Total':>14}")
    print(f"  {'─'*8}  {'─'*14}  {'─'*14}  {'─'*14}")
    for iface, d in iface_deltas.items():
        total = d["in_rate"] + d["out_rate"]
        print(f"  {iface:<8}  {rate_human(d['in_rate']):>14}  {rate_human(d['out_rate']):>14}  {rate_human(total):>14}")

    # ── Connection classification ─────────────────────────────────────────────
    lan_conns  = [c for c in conns if c["is_lan"]]
    inet_conns = [c for c in conns if not c["is_lan"]]

    lan_ips  = sorted({c["remote_ip"] for c in lan_conns})
    inet_ips = sorted({c["remote_ip"] for c in inet_conns})

    total_conns = len(conns) or 1
    inet_frac   = len(inet_conns) / total_conns
    lan_frac    = len(lan_conns)  / total_conns

    print()
    print(f"  Active Connection Breakdown  ({len(conns)} total)")
    print(f"  ┌──────────────────────────────────────────────────────────┐")
    print(f"  │  Category    Connections   Unique IPs   Share            │")
    print(f"  ├──────────────────────────────────────────────────────────┤")
    print(f"  │  🌐 Internet  {len(inet_conns):>5}         {len(inet_ips):>5}        "
          f"{bar(inet_frac, 18)} {inet_frac*100:4.0f}%  │")
    print(f"  │  🏠 LAN       {len(lan_conns):>5}         {len(lan_ips):>5}        "
          f"{bar(lan_frac,  18)} {lan_frac*100:4.0f}%  │")
    print(f"  └──────────────────────────────────────────────────────────┘")

    # ── Remote IP lists ───────────────────────────────────────────────────────
    if inet_ips:
        print()
        print(f"  🌐 Internet remote IPs ({len(inet_ips)} unique):")
        for ip in inet_ips[:12]:
            print(f"      {ip}")
        if len(inet_ips) > 12:
            print(f"      … and {len(inet_ips)-12} more")

    if lan_ips:
        print()
        print(f"  🏠 LAN remote IPs ({len(lan_ips)} unique):")
        for ip in lan_ips[:12]:
            print(f"      {ip}")
        if len(lan_ips) > 12:
            print(f"      … and {len(lan_ips)-12} more")

    # ── Top connections ───────────────────────────────────────────────────────
    if inet_conns:
        print()
        print(f"  🌐 Internet connections (top 10):")
        print(f"  {'Proto':<6}  {'Remote IP':<22}  {'Port':<6}  State")
        print(f"  {'─'*6}  {'─'*22}  {'─'*6}  {'─'*15}")
        for c in inet_conns[:10]:
            print(f"  {c['proto']:<6}  {c['remote_ip']:<22}  {c['remote_port']:<6}  {c['state']}")

    if lan_conns:
        print()
        print(f"  🏠 LAN connections (top 10):")
        print(f"  {'Proto':<6}  {'Remote IP':<22}  {'Port':<6}  State")
        print(f"  {'─'*6}  {'─'*22}  {'─'*6}  {'─'*15}")
        for c in lan_conns[:10]:
            print(f"  {c['proto']:<6}  {c['remote_ip']:<22}  {c['remote_port']:<6}  {c['state']}")

    print()
    print(f"  Refreshing every {SAMPLE_SECS}s  │  Ctrl+C to quit")

# ── Main loop ─────────────────────────────────────────────────────────────────

def main():
    print("Initialising… (collecting first sample)")
    prev_stats = get_iface_stats()
    prev_time  = time.time()
    time.sleep(SAMPLE_SECS)

    try:
        while True:
            now        = time.time()
            elapsed    = now - prev_time
            curr_stats = get_iface_stats()
            conns      = get_connections()

            # Compute per-interface deltas
            iface_deltas: dict[str, dict] = {}
            for iface in WATCH_IFACES:
                prev = prev_stats.get(iface, {"ibytes": 0, "obytes": 0})
                curr = curr_stats.get(iface, {"ibytes": 0, "obytes": 0})
                d_in  = max(0, curr["ibytes"] - prev["ibytes"])
                d_out = max(0, curr["obytes"] - prev["obytes"])
                iface_deltas[iface] = {
                    "in_bytes":  d_in,
                    "out_bytes": d_out,
                    "in_rate":   d_in  / elapsed,
                    "out_rate":  d_out / elapsed,
                }

            print_monitor(iface_deltas, elapsed, conns)

            prev_stats = curr_stats
            prev_time  = now
            time.sleep(SAMPLE_SECS)

    except KeyboardInterrupt:
        print("\n\nMonitor stopped.")

if __name__ == "__main__":
    main()
