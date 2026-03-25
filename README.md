# tcp-custom-cc — Hybrid RTT-Aware TCP Congestion Control

A loadable Linux kernel module implementing a custom TCP congestion control
algorithm that combines **loss-based** detection with **RTT-aware** adaptation
for improved throughput, lower latency, and early congestion avoidance.

---

## Overview

Standard loss-based algorithms (Reno, CUBIC) only react *after* packets are
dropped.  By that point, router buffers may already be saturated and latency
has spiked — the classic **bufferbloat** problem.

**mycc** augments traditional loss-based control with continuous RTT
monitoring.  When round-trip times begin to rise — a signal that queues are
building — the algorithm throttles its growth rate *before* drops occur.
When RTT is stable, it grows the window more aggressively than standard
Reno-style additive increase.

### Key ideas

| Concept | Mechanism |
|---|---|
| Slow-start exit | Leave slow start early if RTT inflates > 12.5 % above baseline |
| Adaptive AI | Scale additive increase by 1.5× (RTT stable) or 0.5× (RTT rising) |
| Multiplicative decrease | Reduce cwnd to ~70 % on loss (configurable β) |
| RTT baseline refresh | Re-initialise rtt_min every 10 s to track path changes |
| Undo | Restore pre-loss cwnd on spurious retransmit detection |

---

## Requirements

- Linux kernel ≥ 5.4 with kernel headers installed
- GCC and GNU Make
- Root / sudo access (to load kernel modules and change sysctl)
- `iperf3` (benchmarking)
- `python3` (optional, for pretty-printing benchmark results)

### Install kernel headers (Ubuntu / Debian)

```bash
sudo apt update
sudo apt install build-essential linux-headers-$(uname -r)
```

---

## Quick Start

```bash
# 1. Build
make

# 2. Load the module
sudo insmod tcp_mycc.ko
# or
./scripts/load.sh

# 3. Activate the algorithm system-wide
sudo sysctl -w net.ipv4.tcp_congestion_control=mycc
# or
./scripts/set_algo.sh mycc

# 4. Verify
sysctl net.ipv4.tcp_congestion_control
# → net.ipv4.tcp_congestion_control = mycc

# 5. Run a benchmark (with iperf3 -s running on the remote host)
./test/iperf_test.sh <server_ip> 30

# 6. Unload when finished
./scripts/unload.sh
```

---

## Project Structure

```
tcp-custom-cc/
├── src/
│   ├── tcp_mycc.c          # Core congestion control implementation
│   └── tcp_mycc.h          # Per-connection state and helpers
├── include/
│   └── config.h            # All tunable parameters
├── scripts/
│   ├── load.sh             # Build & load module
│   ├── unload.sh           # Unload module, restore default CC
│   └── set_algo.sh         # Switch active CC algorithm
├── test/
│   ├── iperf_test.sh       # Throughput benchmark (single algo)
│   ├── latency_test.sh     # RTT + TCP socket monitoring
│   └── compare.sh          # Side-by-side algo comparison
├── logs/
│   └── results/            # Benchmark output files
├── report/
│   └── analysis.md         # Performance analysis write-up
├── Makefile                # Kbuild-based build system
└── README.md               # This file
```

---

## Algorithm Details

### Per-connection state (`struct mycc_data`)

| Field | Purpose |
|---|---|
| `rtt_min_us` | Minimum RTT observed in the current epoch |
| `rtt_latest_us` | Most recent RTT sample |
| `rtt_cnt` | Total RTT samples collected |
| `last_cwnd` | Saved cwnd before loss (for undo) |
| `epoch_start` | Jiffies timestamp for rtt_min refresh |
| `rtt_above_thresh` | Flag: RTT currently exceeds threshold |

### Phases

1. **Slow Start** — exponential cwnd growth via `tcp_slow_start()`.  
   If RTT rises > 12.5 % above rtt_min, transition to congestion avoidance
   early (before the standard ssthresh trigger).

2. **Congestion Avoidance** — additive increase scaled by RTT health:
   - RTT stable: increase numerator scaled by 1.5× → faster convergence
   - RTT rising: increase numerator scaled by 0.5× → pre-emptive slow-down

3. **Loss Response** — multiplicative decrease (β ≈ 0.70):
   `ssthresh = cwnd × 0.70`, then re-enter congestion avoidance.

4. **Undo** — if the kernel determines a loss was spurious, restore the
   saved `last_cwnd`.

### Tuning

All constants live in `include/config.h`.  Key knobs:

| Parameter | Default | Effect |
|---|---|---|
| `MYCC_BETA_NUM` | 717 (≈0.70) | Aggressiveness of loss response |
| `MYCC_RTT_THRESH_NUM` | 256 (25 %) | Sensitivity to RTT increase |
| `MYCC_RTT_SCALE_SLOW` | 512 (0.5×) | AI rate when RTT is rising |
| `MYCC_RTT_SCALE_FAST` | 1536 (1.5×) | AI rate when RTT is stable |
| `MYCC_SS_RTT_THRESH` | 128 (12.5 %) | RTT threshold to exit slow start |
| `MYCC_RTT_WIN_SECS` | 10 | Epoch length for rtt_min refresh |

---

## Benchmarking

### Single-algorithm throughput

```bash
# Start iperf3 server on the remote host
ssh remote 'iperf3 -s -D'

# Run test
./test/iperf_test.sh <remote_ip> 30
```

### Compare algorithms

```bash
./test/compare.sh <remote_ip> 20
```

Produces a table like:

```
Algorithm    Sent(Mbps)   Recv(Mbps)    Retrans
---------   ----------   ----------    -------
cubic          941.23       940.87         12
reno           912.55       912.10         18
mycc           938.70       938.44          6
```

### Network impairment (simulate WAN)

Use `tc` / `netem` to add delay and loss:

```bash
# Add 50 ms delay + 1% loss on the egress interface
sudo tc qdisc add dev eth0 root netem delay 50ms loss 1%

# Run test
./test/compare.sh <remote_ip> 30

# Clean up
sudo tc qdisc del dev eth0 root
```

---

## Debugging

```bash
# Check kernel log for module messages
dmesg | grep mycc

# View current CC and available algorithms
sysctl net.ipv4.tcp_congestion_control
sysctl net.ipv4.tcp_available_congestion_control

# Live TCP socket stats
watch -n1 'ss -tin state established'
```

---

## Safety Notes

- The module uses `BUILD_BUG_ON` to ensure the private data struct fits
  within the kernel-allocated `ICSK_CA_PRIV_SIZE` at compile time.
- All arithmetic uses integer / fixed-point math; no floating point in
  kernel space.
- cwnd is always clamped to `[MYCC_MIN_CWND, MYCC_MAX_CWND]`.
- The module is `GPL`-licensed and uses only exported kernel symbols.

---

## License

This project is released under the **GNU General Public License v2.0**
(GPL-2.0), consistent with the Linux kernel's licensing requirements for
loadable modules that use `tcp_register_congestion_control()`.
