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
