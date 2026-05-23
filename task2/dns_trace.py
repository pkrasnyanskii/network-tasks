"""
Task 2 — DNS lookup + traceroute → CSV
Usage: python dns_trace.py [domains_file]
"""

import csv
import platform
import re
import socket
import subprocess
import sys
from datetime import datetime
from pathlib import Path

DOMAINS = [
    "google.com",
    "github.com",
    "youtube.com",
    "stackoverflow.com",
    "reddit.com",
    "wikipedia.org",
    "amazon.com",
    "cloudflare.com",
    "twitter.com",
    "linkedin.com",
]

IS_WINDOWS = platform.system() == "Windows"


def dns_lookup(domain: str) -> str | None:
    try:
        return socket.gethostbyname(domain)
    except socket.gaierror as e:
        print(f"    DNS error: {e}")
        return None


def run_traceroute(ip: str) -> str:
    cmd = (
        ["tracert", "-d", "-h", "20", ip]
        if IS_WINDOWS
        else ["traceroute", "-n", "-m", "20", ip]
    )
    try:
        result = subprocess.run(cmd, capture_output=True, text=True, timeout=90)
        return result.stdout
    except subprocess.TimeoutExpired:
        return "TIMEOUT"
    except FileNotFoundError:
        return "NOT_FOUND"


def parse_hops(output: str) -> list[dict]:
    hops = []
    ip_re = re.compile(r"\b(\d{1,3}(?:\.\d{1,3}){3})\b")

    for line in output.splitlines():
        hop_match = re.match(r"^\s*(\d+)", line)
        if not hop_match:
            continue
        hop_num = int(hop_match.group(1))
        ips = ip_re.findall(line)
        hop_ip = ips[0] if ips else "*"
        rtts = re.findall(r"(\d+)\s*ms", line)
        avg_rtt = (
            str(round(sum(int(r) for r in rtts) / len(rtts), 1)) if rtts else "*"
        )
        hops.append({"hop": hop_num, "hop_ip": hop_ip, "hop_rtt_ms": avg_rtt})

    return hops


def main():
    domains = DOMAINS
    if len(sys.argv) > 1:
        domains = Path(sys.argv[1]).read_text().splitlines()
        domains = [d.strip() for d in domains if d.strip()]

    timestamp = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    rows: list[dict] = []

    print(f"[{timestamp}] Processing {len(domains)} domains\n")

    for domain in domains:
        print(f"[*] {domain}")
        ip = dns_lookup(domain)
        if not ip:
            rows.append(
                dict(domain=domain, ip="N/A", hop="", hop_ip="", hop_rtt_ms="", timestamp=timestamp)
            )
            continue

        print(f"    IP: {ip}")
        output = run_traceroute(ip)

        if output in ("TIMEOUT", "NOT_FOUND"):
            rows.append(
                dict(domain=domain, ip=ip, hop="", hop_ip=output, hop_rtt_ms="", timestamp=timestamp)
            )
            continue

        hops = parse_hops(output)
        print(f"    Hops: {len(hops)}")
        for h in hops:
            rows.append(dict(domain=domain, ip=ip, timestamp=timestamp, **h))

    out_file = "dns_traceroute.csv"
    fields = ["domain", "ip", "hop", "hop_ip", "hop_rtt_ms", "timestamp"]
    with open(out_file, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=fields)
        w.writeheader()
        w.writerows(rows)

    print(f"\n[+] Saved {len(rows)} rows → {out_file}")


if __name__ == "__main__":
    main()
