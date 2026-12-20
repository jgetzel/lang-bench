#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
if [ "${1:-}" = --table ]; then
  awk 'function f(k,  i) { for (i = 1; i <= NF; i++) if (index($i, k "=") == 1) return substr($i, length(k) + 2); return "NA" }
    $1 == "hw" { b = f("bench"); be = f("backend"); n = f("n"); c = f("ipc") " | " f("l1d_mpki") " | " f("llc_mpki") " | " f("cache_mpki") " | " f("branch_mpki")
      if (b == "fgame_rust") { cell["fgame_hand " n, be] = c; cell["fgame_natural " n, be] = c; next }
      k = b " " n; if (!(k in seen)) { seen[k] = 1; order[++m] = k }
      cell[k, be] = c }
    $1 == "loc" { k = f("bench") " " f("n"); loc[k] = f("instr_hpl_rust") " | " f("cycles_hpl_rust") " | " f("ms_hpl_rust") " | " f("l1d_miss_hpl_rust") " | " f("llc_miss_hpl_rust") " | " f("flag") }
    END { na = "NA | NA | NA | NA | NA"
      print "| benchmark | n | Lean IPC | L1D | DRAM | L2 | br | hpl IPC | L1D | DRAM | L2 | br | Rust IPC | L1D | DRAM | L2 | br | hpl/Rust instr | cycles | ms | L1D misses | DRAM fills | flag |"
      print "|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|"
      for (i = 1; i <= m; i++) { k = order[i]; split(k, a, " ")
        printf "| %s | %s | %s | %s | %s | %s |\n", a[1], a[2], ((k, "lean") in cell) ? cell[k, "lean"] : na, ((k, "hpl") in cell) ? cell[k, "hpl"] : na, ((k, "rust") in cell) ? cell[k, "rust"] : na, (k in loc) ? loc[k] : "NA | NA | NA | NA | NA | NA" } }'
  exit
fi
echo "locality date=$(date +%F) commit=${GATE_COMMIT:-$(git rev-parse --short=10 HEAD 2>/dev/null || echo unknown)} cpu=\"$(sed -n 's/^model name\t: //p' /proc/cpuinfo | head -1)\" load_start=$(cut -d' ' -f1-3 /proc/loadavg | tr ' ' ,) nmi_watchdog=$(cat /proc/sys/kernel/nmi_watchdog)"
T=$(mktemp); trap 'rm -f "$T"' EXIT
for p in ${PARTS:-real kernels fgame}; do
  case $p in
    real) real/run3.sh | grep '^hw ' ;;
    kernels) BACKENDS="lean hpl rust" NOLOG=1 ./measure.sh | grep '^hw ' ;;
    fgame) fgame/measure.sh ${FGAME_K:-10000 100000} | sed -n 's/^fgame hw /hw /p' ;;
    *) echo "locality: unknown part '$p'; PARTS takes real, kernels, fgame" >&2; exit 2 ;;
  esac | tee -a "$T"
  echo "locality part=$p load_after=$(cut -d' ' -f1-3 /proc/loadavg | tr ' ' ,)"
done
awk 'function f(k,  i) { for (i = 1; i <= NF; i++) if (index($i, k "=") == 1) return substr($i, length(k) + 2); return "NA" }
  function r(a, b) { return (a ~ /^[0-9.]+$/ && b ~ /^[0-9.]+$/ && b + 0 > 0) ? a / b : "NA" }  # +0: the fields are strings
  function s(x) { return x == "NA" ? x : sprintf("%.2f", x) }
  function put(k, be,  j) { for (j = 1; j <= nk; j++) v[k, be, K[j]] = f(K[j]) }
  BEGIN { nk = split("instructions cycles ms l1d_mpki llc_mpki ipc l1d_miss llc_miss", K, " ") }
  { b = f("bench"); n = f("n"); be = f("backend")
    if (b == "fgame_rust") { put("fgame_hand " n, be); put("fgame_natural " n, be); next }
    k = b " " n; if (!(k in seen)) { seen[k] = 1; order[++m] = k }; put(k, be) }
  END { for (i = 1; i <= m; i++) { k = order[i]; split(k, a, " ")
    ri = r(v[k, "hpl", "instructions"], v[k, "rust", "instructions"]); rc = r(v[k, "hpl", "cycles"], v[k, "rust", "cycles"])
    rl = r(v[k, "hpl", "l1d_mpki"], v[k, "rust", "l1d_mpki"]); rm = r(v[k, "hpl", "llc_mpki"], v[k, "rust", "llc_mpki"])
    fl = ""; if (ri != "NA" && rc != "NA" && rc > ri * 1.05) fl = "time>instr"
    if (rl != "NA" && rl > 1.5 && v[k, "hpl", "l1d_mpki"] + 0 >= 0.05) fl = fl (fl == "" ? "" : "+") "l1d>1.5x"
    if (rm != "NA" && rm > 1.5 && v[k, "hpl", "llc_mpki"] + 0 >= 0.05) fl = fl (fl == "" ? "" : "+") "llc>1.5x"
    printf "loc bench=%s n=%s instr_hpl_rust=%s cycles_hpl_rust=%s ms_hpl_rust=%s l1d_mpki_hpl_rust=%s llc_mpki_hpl_rust=%s l1d_miss_hpl_rust=%s llc_miss_hpl_rust=%s ipc_hpl=%s ipc_rust=%s flag=%s\n",
      a[1], a[2], s(ri), s(rc), s(r(v[k, "hpl", "ms"], v[k, "rust", "ms"])), s(rl), s(rm), s(r(v[k, "hpl", "l1d_miss"], v[k, "rust", "l1d_miss"])), s(r(v[k, "hpl", "llc_miss"], v[k, "rust", "llc_miss"])), v[k, "hpl", "ipc"], v[k, "rust", "ipc"], (fl == "" ? "ok" : fl) } }' "$T"
