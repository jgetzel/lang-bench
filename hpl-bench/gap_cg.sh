#!/usr/bin/env bash
. "$(dirname "$0")/../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
out=$1; shift; mkdir -p "$out"
SPECS=${*:-nbody:100000 tokenizer:200000 pipeline:100000 zipdot:100000 qsort:100000 hashmap:1000000 prefix:1000000}
for spec in $SPECS; do
  b=${spec%%:*}; n=${spec##*:}; name=${b#real/}
  for be in hpl lean rust; do
    case $b in real/*) [ $be = rust ] && continue; bin=real/$be/.lake/build/bin/$name ;;
      *) bin=$be/.lake/build/bin/$b; [ $be = rust ] && bin=rust/target/release/$b ;; esac
    [ -x "$bin" ] || { echo "gap_cg: $bin missing; build it first (bench/run.sh)" >&2; exit 1; }
    cg=$out/$name.$be.cg; cp "$bin" "$out/$name.$be.bin"
    valgrind --tool=callgrind --dump-instr=yes --callgrind-out-file="$cg" "$bin" "$n" >/dev/null 2>"$out/$name.$be.log"
    callgrind_annotate --inclusive=yes --threshold=100 "$cg" > "$out/$name.$be.incl" 2>/dev/null
    callgrind_annotate --inclusive=no --threshold=100 "$cg" > "$out/$name.$be.self" 2>/dev/null
    python3 - "$name" "$be" "$n" "$out/$name.$be" <<'PY'
import re, sys
b, be, n, base = sys.argv[1:5]
def rows(path):
    total, r = None, []
    for l in open(path):
        m = re.match(r"^\s*([\d,]+) \(\s*[\d.]+%\)\s+(.*?)\s*$", l)
        if not m: continue
        v, fn = int(m.group(1).replace(",", "")), re.sub(r" \[.*\]$", "", m.group(2))
        if "PROGRAM TOTALS" in fn: total = v
        else: r.append((v, fn.split(":", 1)[-1] if fn.startswith(("???:", "/")) else fn))
    return total, r
total, incl = rows(base + ".incl"); _, slf = rows(base + ".self"); sd = {f: v for v, f in slf}
for v, fn in incl[:30]:
    print(f"cg bench={b} backend={be} n={n} fn={fn} incl={v} self={sd.get(fn, 0)} total={total}")
PY
  done
done
