#!/usr/bin/env bash
set -euo pipefail

ALGO="${1:-mycc}"

echo "=== TCP Congestion Control ==="
echo "Available : $(sysctl -n net.ipv4.tcp_available_congestion_control)"
echo "Current   : $(sysctl -n net.ipv4.tcp_congestion_control)"
echo ""

AVAILABLE=$(sysctl -n net.ipv4.tcp_available_congestion_control)
if ! echo "$AVAILABLE" | grep -qw "$ALGO"; then
  echo "[-] Algorithm '${ALGO}' not available."
  echo "    Make sure the module is loaded (scripts/load.sh)."
  exit 1
fi

echo "[*] Setting congestion control to '${ALGO}'..."
sudo sysctl -w net.ipv4.tcp_congestion_control="$ALGO"
echo "[+] Active  : $(sysctl -n net.ipv4.tcp_congestion_control)"
