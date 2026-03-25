#!/usr/bin/env bash
set -euo pipefail

MODULE="tcp_mycc"
DEFAULT_CC="cubic"

CURRENT=$(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null || echo "")
if [[ "$CURRENT" == "mycc" ]]; then
  echo "[*] Switching congestion control back to ${DEFAULT_CC}..."
  sudo sysctl -w net.ipv4.tcp_congestion_control="$DEFAULT_CC"
fi

if lsmod | grep -q "^${MODULE}"; then
  echo "[*] Unloading ${MODULE}..."
  sudo rmmod "$MODULE"
  echo "[+] ${MODULE} unloaded."
else
  echo "[*] ${MODULE} is not loaded."
fi
