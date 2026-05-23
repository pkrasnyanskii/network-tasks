#!/usr/bin/env bash
# Task 3 — Capture SSH traffic with tcpdump
# Captures the full TCP handshake, TLS negotiation, and session close.
# Usage: ./capture_ssh.sh <remote_host> [output.pcap]
set -euo pipefail

REMOTE_HOST="${1:?Usage: $0 <remote_host> [output.pcap]}"
OUTPUT="${2:-ssh_capture.pcap}"
IFACE="${IFACE:-any}"  # override with: IFACE=eth0 ./capture_ssh.sh ...

echo "==> Starting tcpdump on interface '$IFACE', capturing SSH traffic to $REMOTE_HOST"
echo "    Output: $OUTPUT"
echo "    Press Ctrl+C after your SSH session ends to stop capture."
echo ""

# Start tcpdump in background
sudo tcpdump \
    -i "$IFACE" \
    -w "$OUTPUT" \
    "host $REMOTE_HOST and tcp port 22" &

TCPDUMP_PID=$!
echo "tcpdump PID: $TCPDUMP_PID"
sleep 1  # give tcpdump time to start

# Open the SSH connection (this will prompt for key passphrase if set)
echo "==> Connecting to $REMOTE_HOST ..."
ssh "$REMOTE_HOST" "echo 'SSH session established'; uptime; echo 'Closing session'; exit"

echo ""
echo "==> SSH session closed. Stopping tcpdump..."
sudo kill "$TCPDUMP_PID" 2>/dev/null || true
wait "$TCPDUMP_PID" 2>/dev/null || true

echo "==> Capture saved to $OUTPUT"
echo ""
echo "Analyze with:"
echo "  tcpdump -r $OUTPUT -nn -v"
echo "  wireshark $OUTPUT"
echo ""
echo "Key frames to look for:"
echo "  [S]           — SYN           (TCP handshake step 1)"
echo "  [S.]          — SYN-ACK       (TCP handshake step 2)"
echo "  [.]           — ACK           (TCP handshake step 3)"
echo "  Client Hello  — TLS/SSH negotiation begins"
echo "  Server Hello  — server responds with cipher suite"
echo "  [P.]          — PSH+ACK       — encrypted data transfer"
echo "  [F.]          — FIN           — session teardown"
echo "  [F.] + [.]    — FIN-ACK pair  — graceful close"
