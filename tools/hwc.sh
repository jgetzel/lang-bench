# Copied from high-perf-lean bench/hwc.sh at 927a97d8 (local repository, same owner); unchanged below this line.
# Sourced by the measuring scripts (bench/real/run3.sh, bench/fgame/measure.sh, bench/measure.sh, bench/gate.sh): hardware counters
# user space only (:u). Two runs of the command, four events then two: the ryzen-5-5600x has six counters and the NMI watchdog holds one,
# so six events in one run are multiplexed to 83% (measured) and instructions stop being exact. hw_pct says if perf multiplexed anyway.
#   hwc CMD...       run CMD twice under perf stat (stdout discarded), print one line of key=value fields:
#                    cycles instructions ipc l1d_miss llc_miss cache_miss branch_miss l1d_mpki llc_mpki cache_mpki branch_mpki hw_pct
#   hwc_run CMD...   the same runs, the seven raw words: cycles instructions l1d_miss llc_miss cache_miss branch_miss hw_pct
#   hwc_raw          the seven raw words from `perf stat -x, -e $HWC_EV` output on stdin (a caller that runs perf itself, one run:
#                    bench/gate.sh; HWC_EV is the first four events, so llc_miss and cache_miss are NA there)
#   hwc_line W1..W7  the key=value line from the seven raw words
# *_mpki: misses per 1000 instructions. ipc: instructions per cycle. NA: perf or the event is missing.
# hw_pct: smallest share of the run an event was counted; under 100 perf multiplexed and the counts are scaled estimates.
# l1d_miss: L1-dcache-load-misses (Zen: L1D misses that ask L2, 0xc860).
# cache_miss: perf's cache-misses (Intel: last-level misses; AMD Zen: L2 misses, data and instruction, event 0x0964).
# llc_miss: LLC-load-misses where the CPU has it; else ls_any_fills_from_sys.mem_io_local (AMD Zen 3, the ryzen-5-5600x: L1D fills that
# came from DRAM, demand and prefetch); else NA. HWC_LLC=<event> overrides, HWC_LLC= turns it off.
if [ -z "${HWC_LLC+x}" ]; then
  HWC_LLC=
  for hwc_e in LLC-load-misses ls_any_fills_from_sys.mem_io_local; do
    if hwc_o=$(perf stat -x, -e "$hwc_e:u" true 2>&1) && ! grep -q '<not' <<<"$hwc_o"; then HWC_LLC=$hwc_e; break; fi
  done
fi
HWC_EV=cycles:u,instructions:u,L1-dcache-load-misses:u,branch-misses:u
HWC_EV2=cache-misses:u${HWC_LLC:+,$HWC_LLC:u}
hwc_raw() {
  awk -F, -v llc="$HWC_LLC:u" 'function g(e) { return (e in v) ? v[e] : "NA" }
    $3 ~ /:u$/ && $1 ~ /^[0-9]+$/ { v[$3] = $1; if (pct == "" || $5 + 0 < pct) pct = $5 + 0 }
    END { print g("cycles:u"), g("instructions:u"), g("L1-dcache-load-misses:u"), g(llc), g("cache-misses:u"), g("branch-misses:u"), (pct == "" ? "NA" : pct) }'
}
hwc_line() {
  awk -v c="$1" -v i="$2" -v l="$3" -v m="$4" -v x="$5" -v b="$6" -v p="$7" '
    function r(a, d, k, f) { return (a ~ /^[0-9]+$/ && d ~ /^[0-9]+$/ && d > 0) ? sprintf(f, a / d * k) : "NA" }
    BEGIN { printf "cycles=%s instructions=%s ipc=%s l1d_miss=%s llc_miss=%s cache_miss=%s branch_miss=%s l1d_mpki=%s llc_mpki=%s cache_mpki=%s branch_mpki=%s hw_pct=%s\n",
      c, i, r(i, c, 1, "%.2f"), l, m, x, b, r(l, i, 1000, "%.3f"), r(m, i, 1000, "%.3f"), r(x, i, 1000, "%.3f"), r(b, i, 1000, "%.3f"), p }'
}
hwc_run() { { perf stat -x, -e "$HWC_EV" "$@" 2>&1 >/dev/null; perf stat -x, -e "$HWC_EV2" "$@" 2>&1 >/dev/null; } | hwc_raw; }
hwc() { hwc_line $(hwc_run "$@"); }
