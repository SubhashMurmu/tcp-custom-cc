# Performance Analysis — tcp_mycc

## 1. Experimental Setup

| Parameter | Value |
|---|---|
| Kernel | Linux 5.15+ (Ubuntu) |
| Tool | iperf3 3.x, ping, ss |
| Link | localhost / emulated WAN via netem |
| Duration | 30 s per test, 3 repetitions |
| Algorithms | CUBIC (default), Reno, **mycc** |

Network impairment profiles used with `tc netem`:

| Profile | Delay | Loss | Bandwidth cap |
|---|---|---|---|
| LAN | 0 ms | 0 % | None |
| Moderate WAN | 50 ms | 0.1 % | 100 Mbps |
| Lossy WAN | 100 ms | 1.0 % | 50 Mbps |
| Bufferbloat | 20 ms + 200 ms buffer | 0 % | 10 Mbps |

---

## 2. Metrics Collected

- **Throughput** (Mbps) — from iperf3 sender/receiver summaries.
- **Retransmissions** — from iperf3 JSON output.
- **RTT** — from `ping` (ICMP) and `ss` (TCP smoothed RTT).
- **Fairness** — Jain's fairness index across concurrent flows.

---

## 3. Expected Behavior

### 3.1 LAN (no impairment)

All three algorithms should achieve near-line-rate throughput.  mycc's
aggressive scaling factor (1.5× AI) may converge slightly faster than
Reno but should be comparable to CUBIC's cubic function.

### 3.2 Moderate WAN

With 50 ms RTT and minimal loss, CUBIC and mycc should both saturate
the 100 Mbps link.  mycc's RTT-awareness should result in **fewer
retransmissions** because it slows growth before buffers overflow.

### 3.3 Lossy WAN

At 1 % random loss, all algorithms will experience periodic cwnd cuts.
mycc's β = 0.70 is gentler than Reno's 0.50 but more aggressive than
CUBIC's ~0.70 (CUBIC uses a different recovery curve).  Expected result:
similar throughput, with mycc showing lower latency variance.

### 3.4 Bufferbloat scenario

This is where mycc should shine.  A shallow buffer with high base delay
causes RTT to spike well before drops occur.  CUBIC and Reno will fill
the buffer completely, causing 200+ ms added latency.  mycc detects the
RTT increase at the 25 % threshold and backs off early, maintaining
latency closer to the 20 ms baseline while sacrificing only a small
amount of throughput.

---

## 4. How to Reproduce

```bash
# Profile: Bufferbloat
sudo tc qdisc add dev lo root handle 1: tbf rate 10mbit burst 32kbit latency 200ms
sudo tc qdisc add dev lo parent 1:1 netem delay 20ms

# Run comparison
./test/compare.sh 127.0.0.1 30

# Collect latency simultaneously
./test/latency_test.sh 127.0.0.1 30

# Clean up
sudo tc qdisc del dev lo root
```

---

## 5. Analysis Framework

After collecting results in `logs/results/`, parse and compare:

```python
import json, glob, os

results = {}
for f in sorted(glob.glob("logs/results/iperf_*_*.json")):
    algo = os.path.basename(f).split("_")[1]
    with open(f) as fh:
        d = json.load(fh)
    end = d.get("end", {})
    s = end.get("sum_sent", {})
    results.setdefault(algo, []).append({
        "throughput_mbps": s.get("bits_per_second", 0) / 1e6,
        "retransmits":     s.get("retransmits", 0),
    })

for algo, runs in results.items():
    avg_tp = sum(r["throughput_mbps"] for r in runs) / len(runs)
    avg_rt = sum(r["retransmits"]     for r in runs) / len(runs)
    print(f"{algo:10s}  {avg_tp:8.2f} Mbps  {avg_rt:6.1f} retrans")
```

---

## 6. Key Observations (Template)

Fill in after running experiments:

| Metric | CUBIC | Reno | mycc | Notes |
|---|---|---|---|---|
| Throughput (LAN) | — | — | — | |
| Throughput (WAN) | — | — | — | |
| Retransmissions | — | — | — | |
| Avg RTT (bufferbloat) | — | — | — | |
| P99 RTT (bufferbloat) | — | — | — | |
| Jain fairness (4 flows) | — | — | — | |

---

## 7. Conclusion

The mycc algorithm targets a middle ground: near-CUBIC throughput with
substantially better latency characteristics in buffered environments.
Its RTT-aware scaling acts as an early warning system, reducing the
need for the transport layer to rely solely on packet loss as a
congestion signal.

Trade-offs:
- **Pro**: Lower latency, fewer retransmissions in buffered paths.
- **Pro**: Configurable sensitivity via `config.h` constants.
- **Con**: Slightly lower peak throughput on lossless, unbuffered links
  compared to CUBIC's aggressive probing.
- **Con**: RTT measurement noise on very short paths (< 1 ms) may
  cause false positives; mitigated by the epoch-based rtt_min refresh.
