#!/usr/bin/env bash
# Sample the CPU usage of running processes from /proc.
#
# Works on any Linux x86_64 (only needs bash, awk and /proc); the values are
# reported as a percentage of one core so they can be compared between
# machines and between runs.
#
# Usage: tools/measure.sh [-s SECONDS] [-l LABEL] [-r] [-p PID]...
#   -s SECONDS  sampling window (default 10)
#   -l LABEL    text printed in front of the numbers
#   -r          also print RSS at the start and end of the window
#   -p PID      process to sample (repeatable; default: plasmashell + kwin)
set -euo pipefail

SECS=10
LABEL=""
SHOW_RSS=0
PIDS=()

while [ $# -gt 0 ]; do
    case "$1" in
        -s) SECS="$2"; shift 2 ;;
        -l) LABEL="$2"; shift 2 ;;
        -r) SHOW_RSS=1; shift ;;
        -p) PIDS+=("$2"); shift 2 ;;
        -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
        *) echo "unknown argument: $1" >&2; exit 2 ;;
    esac
done

if [ "${#PIDS[@]}" -eq 0 ]; then
    for name in plasmashell kwin_wayland kwin_x11; do
        pid="$(pgrep -x "$name" | head -1 || true)"
        [ -n "$pid" ] && PIDS+=("$pid")
    done
fi

if [ "${#PIDS[@]}" -eq 0 ]; then
    echo "measure: no processes to sample" >&2
    exit 1
fi

HZ="$(getconf CLK_TCK 2>/dev/null || echo 100)"
cpu_ticks() { awk '{print $14 + $15}' "/proc/$1/stat"; }
rss_kb() { awk '/VmRSS/{print $2}' "/proc/$1/status" 2>/dev/null || echo 0; }

declare -a before got_rss
for pid in "${PIDS[@]}"; do
    before+=("$(cpu_ticks "$pid")")
    got_rss+=("$(rss_kb "$pid")")
done

t_start="$(date +%s%N)"
sleep "$SECS"
t_end="$(date +%s%N)"

wall_ns=$((t_end - t_start))
i=0
for pid in "${PIDS[@]}"; do
    now="$(cpu_ticks "$pid")"
    comm="$(cat "/proc/$pid/comm" 2>/dev/null || echo "$pid")"
    awk -v label="${LABEL}${LABEL:+: }$comm" \
        -v pid="$pid" \
        -v delta="$((now - before[i]))" \
        -v hz="$HZ" \
        -v wall="$wall_ns" \
        -v rss0="${got_rss[i]}" \
        -v rss1="$(rss_kb "$pid")" \
        -v showrss="$SHOW_RSS" 'BEGIN {
            wall_s = wall / 1e9
            cpu_s = delta / hz
            pct = (cpu_s / wall_s) * 100
            printf "%-22s pid %-7s %6.2f%% of one core   (%7.1f ms CPU per second of wall)\n",
                   label, pid, pct, pct * 10
            if (showrss == 1) {
                printf "%-22s rss %s kB -> %s kB\n", "", rss0, rss1
            }
        }'
    i=$((i + 1))
done
