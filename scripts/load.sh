#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
MODULE="tcp_mycc"

cd "$PROJECT_DIR"

if [[ ! -f "${MODULE}.ko" ]] ||
  find src/ include/ -newer "${MODULE}.ko" 2>/dev/null | grep -q .; then
  echo "[*] Building module..."
  make -j"$(nproc)"
fi

if lsmod | grep -q "^${MODULE}"; then
  echo "[*] Removing old ${MODULE} module..."
  sudo rmmod "$MODULE"
fi

echo "[*] Loading ${MODULE}..."
sudo insmod "${MODULE}.ko"

# Verify
if lsmod | grep -q "^${MODULE}"; then
  echo "[+] ${MODULE} loaded successfully."
  echo "    Available algorithms: $(sysctl -n net.ipv4.tcp_available_congestion_control)"
else
  echo "[-] Failed to load ${MODULE}." >&2
  exit 1
fi
