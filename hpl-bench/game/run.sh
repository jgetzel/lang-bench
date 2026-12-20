#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
. ../../bench/hplcc.sh; hpl_fresh . hpl
json=0; [ "${1:-}" = "--json" ] && { json=1; shift; }
(lake build) >&2
[ -z "${DEFER:-}" ] || (cd hpl && lake build -R -K defer="$DEFER" && cp .lake/build/bin/game .lake/game-defer) >&2
(cd hpl && lake build -R) >&2
(cd ../rust && cargo build --release --bin game) >&2
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
LANGS="lean hpl ${DEFER:+hpl-defer }rust"
for spec in lean:.lake/build/bin/game hpl:hpl/.lake/build/bin/game ${DEFER:+hpl-defer:hpl/.lake/game-defer} rust:../rust/target/release/game; do
  l=${spec%%:*}; bin=${spec#*:}
  [ -x "$bin" ] || { echo "no binary for $l: $bin" >&2; exit 1; }
  echo "load_before $(cut -d' ' -f1 /proc/loadavg)" > "$T/$l.load"
  for _ in $(seq "${RUNS:-3}"); do "$bin" --json --times "$@" >> "$T/$l.json"; done
  echo "load_after $(cut -d' ' -f1 /proc/loadavg)" >> "$T/$l.load"
done
ck=$(sed 's/.*"checksum":\([0-9]*\).*/\1/' "$T"/*.json | sort -u)
[ "$(wc -l <<<"$ck")" = 1 ] || { echo "CHECKSUM MISMATCH across runs/languages: $(tr '\n' ' ' <<<"$ck")" >&2; exit 1; }
for l in $LANGS; do
  awk -v lang=$l -v json=$json -v loads="$(tr '\n' ' ' < "$T/$l.load")" '
  function pct(a, n, num, den) { return a[int((n * num + den - 1) / den)] }
  function emit(view, t, n, total,   s, i, idx, r, m) {  # t[1..n] frame times
    for (i = 1; i <= n; i++) s[i] = t[i]; asort(s)
    for (i = 1; i <= n; i++) idx[i] = i
    p["p50_ns"] = pct(s,n,50,100); p["p90_ns"] = pct(s,n,90,100); p["p99_ns"] = pct(s,n,99,100); p["p999_ns"] = pct(s,n,999,1000); p["max_ns"] = s[n]
    # worst 5: repeated selection (n is small)
    for (r = 1; r <= 5 && r <= n; r++) { m = 0; for (i = 1; i <= n; i++) if (!(i in used) && (m == 0 || t[i] > t[m])) m = i; used[m] = 1; wf[r] = m - 1; wt[r] = t[m] }
    if (json) {
      out = "\"" view "\":{\"total_ns\":" total
      for (k = 1; k <= 5; k++) { key = (k==1?"p50_ns":k==2?"p90_ns":k==3?"p99_ns":k==4?"p999_ns":"max_ns"); out = out ",\"" key "\":" p[key] }
      out = out ",\"worst\":["; for (r = 1; r <= 5 && r <= n; r++) out = out (r>1?",":"") "[" wf[r] "," wt[r] "]"; return out "]}"
    }
    printf "game %s %s total_ns %d\n", lang, view, total
    for (k = 1; k <= 5; k++) { key = (k==1?"p50_ns":k==2?"p90_ns":k==3?"p99_ns":k==4?"p999_ns":"max_ns"); printf "game %s %s %s %d\n", lang, view, key, p[key] }
    for (r = 1; r <= 5 && r <= n; r++) printf "game %s %s worst rank=%d frame=%d ns=%d rebuild=%s\n", lang, view, r, wf[r], wt[r], ((wf[r] + 1) % K == 0 ? "true" : "false")
    delete used
    return ""
  }
  { match($0, /"times":\[[0-9,]*\]/); ts = substr($0, RSTART + 9, RLENGTH - 10); n = split(ts, a, ",")
    match($0, /"total_ns":[0-9]+/); tot = substr($0, RSTART + 11, RLENGTH - 11) + 0
    match($0, /"k":[0-9]+/); K = substr($0, RSTART + 4, RLENGTH - 4) + 0
    match($0, /"n":[0-9]+/); N = substr($0, RSTART + 4, RLENGTH - 4) + 0
    match($0, /"checksum":[0-9]+/); C = substr($0, RSTART + 11, RLENGTH - 11)
    if (best == "" || tot < best) { best = tot; for (i = 1; i <= n; i++) bt[i] = a[i] }
    for (i = 1; i <= n; i++) { if (!(i in mn) || a[i] + 0 < mn[i]) mn[i] = a[i] + 0 }
    runs++ }
  END {
    ms = 0; for (i = 1; i <= n; i++) ms += mn[i]
    if (json) {
      printf "{\"bench\":\"game\",\"lang\":\"%s\",\"n\":%d,\"frames\":%d,\"k\":%d,\"runs\":%d,\"checksum\":%s,\"load\":\"%s\",", lang, N, n, K, runs, C, loads
      a1 = emit("best_run", bt, n, best); a2 = emit("frame_min", mn, n, ms); print a1 "," a2 "}"
    } else {
      printf "game %s config n=%d frames=%d k=%d runs=%d checksum=%s %s\n", lang, N, n, K, runs, C, loads
      emit("best_run", bt, n, best); emit("frame_min", mn, n, ms)
    }
  }' "$T/$l.json"
done > "$T/records"
cat "$T/records"
[ $json = 1 ] && exit 0
echo
for view in frame_min best_run; do
  echo "view $view (ms)"; echo "| lang | p50 | p90 | p99 | p99.9 | max | total |"; echo "|---|---|---|---|---|---|---|"
  for l in $LANGS; do
    g() { grep "^game $l $view $1 " "$T/records" | awk '{print $5}'; }
    awk -v l=$l -v a=$(g p50_ns) -v b=$(g p90_ns) -v c=$(g p99_ns) -v d=$(g p999_ns) -v e=$(g max_ns) -v t=$(g total_ns) 'BEGIN{printf "| %s | %.3f | %.3f | %.3f | %.3f | %.3f | %.0f |\n",l,a/1e6,b/1e6,c/1e6,d/1e6,e/1e6,t/1e6}'
  done; echo
done
