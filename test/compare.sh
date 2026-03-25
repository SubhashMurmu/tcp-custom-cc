set -euo pipefail

SERVER="${1:-127.0.0.1}"
DURATION="${2:-20}"
OUTDIR="$(cd "$(dirname "$0")/../logs/results" && pwd)"
TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
SUMMARY="${OUTDIR}/comparison_${TIMESTAMP}.txt"

ALGOS=("cubic" "reno" "mycc")

echo "=============================================="
echo " Congestion Control Comparison Benchmark"
echo "=============================================="
echo " Server    : ${SERVER}"
echo " Duration  : ${DURATION}s per algorithm"
echo " Algorithms: ${ALGOS[*]}"
echo " Summary   : ${SUMMARY}"
echo "=============================================="
echo ""

mkdir -p "$OUTDIR"

AVAILABLE=$(sysctl -n net.ipv4.tcp_available_congestion_control)

{
    printf "%-10s  %12s  %12s  %10s\n" "Algorithm" "Sent(Mbps)" "Recv(Mbps)" "Retrans"
    printf "%-10s  %12s  %12s  %10s\n" "---------" "----------" "----------" "-------"

    for algo in "${ALGOS[@]}"; do
        if ! echo "$AVAILABLE" | grep -qw "$algo"; then
            printf "%-10s  %12s  %12s  %10s\n" "$algo" "N/A" "N/A" "N/A"
            echo "[!] Skipping ${algo} (not available)" >&2
            continue
        fi

        echo "[*] Testing ${algo}..." >&2
        sudo sysctl -qw net.ipv4.tcp_congestion_control="$algo"
        sleep 1

        JSONFILE="${OUTDIR}/iperf_${algo}_${TIMESTAMP}.json"

        iperf3 \
            --client "$SERVER" \
            --time "$DURATION" \
            --json \
            --logfile "$JSONFILE" 2>/dev/null || {
            printf "%-10s  %12s  %12s  %10s\n" "$algo" "ERROR" "ERROR" "ERROR"
            continue
        }

               if command -v python3 &>/dev/null; then
            python3 -c "
import json
with open('${JSONFILE}') as f:
    d = json.load(f)
end = d.get('end', {})
s = end.get('sum_sent', end.get('streams', [{}])[0].get('sender', {}))
r = end.get('sum_received', end.get('streams', [{}])[0].get('receiver', {}))
sent = s.get('bits_per_second', 0) / 1e6
recv = r.get('bits_per_second', 0) / 1e6
retr = s.get('retransmits', 'N/A')
print(f'${algo:<10}  {sent:>12.2f}  {recv:>12.2f}  {retr!s:>10}')
"
        else
            printf "%-10s  %12s  %12s  %10s\n" "$algo" "?" "?" "?"
        fi

        # Pause between tests
        sleep 2
    done
} | tee "$SUMMARY"

# Restore default
echo ""
echo "[*] Restoring default (cubic)..."
sudo sysctl -qw net.ipv4.tcp_congestion_control=cubic

echo "[+] Done. Full summary: ${SUMMARY}"
