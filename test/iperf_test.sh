#!/usr/bin/env bash
set -euo pipefail

SERVER="${1:-127.0.0.1}"
DURATION="${2:-30}"
PARALLEL="${3:-1}"
OUTDIR="$(cd "$(dirname "$0")/../logs/results" && pwd)"
TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
ALGO="$(sysctl -n net.ipv4.tcp_congestion_control)"
OUTFILE="${OUTDIR}/iperf_${ALGO}_${TIMESTAMP}.json"

echo "=============================================="
echo " iperf3 Throughput Benchmark"
echo "=============================================="
echo " Server     : ${SERVER}"
echo " Duration   : ${DURATION}s"
echo " Streams    : ${PARALLEL}"
echo " Algorithm  : ${ALGO}"
echo " Output     : ${OUTFILE}"
echo "=============================================="
echo ""

mkdir -p "$OUTDIR"

iperf3 \
  --client "$SERVER" \
  --time "$DURATION" \
  --parallel "$PARALLEL" \
  --json \
  --logfile "$OUTFILE" \
  --set-mss 1400

echo ""
echo "[+] Raw JSON saved to: ${OUTFILE}"

if command -v python3 &>/dev/null; then
  python3 -c "
import json, sys
with open('${OUTFILE}') as f:
    d = json.load(f)
end = d.get('end', {})
s = end.get('sum_sent', end.get('streams', [{}])[0].get('sender', {}))
r = end.get('sum_received', end.get('streams', [{}])[0].get('receiver', {}))
print(f\"  Sent     : {s.get('bits_per_second',0)/1e6:.2f} Mbps\")
print(f\"  Received : {r.get('bits_per_second',0)/1e6:.2f} Mbps\")
print(f\"  Retrans  : {s.get('retransmits','N/A')}\")
" 2>/dev/null || echo "(install python3 to see a pretty summary)"
fi
