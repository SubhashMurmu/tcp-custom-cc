#!/usr/bin/env bash
set -euo pipefail

TARGET="${1:-127.0.0.1}"
DURATION="${2:-30}"
OUTDIR="$(cd "$(dirname "$0")/../logs/results" && pwd)"
TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
ALGO="$(sysctl -n net.ipv4.tcp_congestion_control)"

PING_LOG="${OUTDIR}/ping_${ALGO}_${TIMESTAMP}.txt"
SS_LOG="${OUTDIR}/ss_${ALGO}_${TIMESTAMP}.txt"

echo "=============================================="
echo " Latency & TCP Stats Monitor"
echo "=============================================="
echo " Target    : ${TARGET}"
echo " Duration  : ${DURATION}s"
echo " Algorithm : ${ALGO}"
echo " Ping log  : ${PING_LOG}"
echo " SS log    : ${SS_LOG}"
echo "=============================================="
echo ""

mkdir -p "$OUTDIR"

echo "[*] Starting ping..."
ping -i 0.5 -c $((DURATION * 2)) "$TARGET" >"$PING_LOG" 2>&1 &
PING_PID=$!

echo "[*] Collecting TCP socket stats every 1s..."
END=$((SECONDS + DURATION))
{
  while [[ $SECONDS -lt $END ]]; do
    echo "--- $(date +%H:%M:%S) ---"
    ss -tin state established | grep -v "^State" || true
    sleep 1
  done
} >"$SS_LOG" 2>&1

kill "$PING_PID" 2>/dev/null || true
wait "$PING_PID" 2>/dev/null || true

echo ""
echo "[+] Ping results saved to:  ${PING_LOG}"
echo "[+] SS results saved to:    ${SS_LOG}"

echo ""
echo "=== Ping Summary ==="
tail -3 "$PING_LOG" 2>/dev/null || echo "(no ping data)"

echo ""
echo "=== Sample TCP Socket Info ==="
head -20 "$SS_LOG" 2>/dev/null || echo "(no ss data)"
