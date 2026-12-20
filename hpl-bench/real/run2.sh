#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
. ../../bench/hplcc.sh; hpl_fresh lean hpl
N=${N:-5}
CPU=${CPU:-$(taskset -pc $$ | sed 's/.*: //; s/.*[,-]//')}
if [ -z "${NOBUILD:-}" ]; then (cd lean && lake build) >&2; (cd hpl && lake build) >&2; fi
SPECS="dijkstra:Dijkstra:40000 bytecodevm:BytecodeVM:300000 csv:Csv:500000 ray:Ray:1000 kruskal:Kruskal:300000"
T=${TMPDIR:-/tmp}/real2.$$; mkdir -p "$T"; trap 'rm -rf "$T"' EXIT
for spec in $SPECS; do
  IFS=: read -r exe mod n <<<"$spec"
  [[ " ${ONLY:-$exe} " == *" $exe "* ]] || continue
  for be in lean hpl; do
    bin=$be/.lake/build/bin/$exe
    out=$(taskset -c "$CPU" "$bin" "$n"); echo "$out" | awk '{$NF=""; print}' > "$T/$be.out"
    min=""
    for _ in $(seq "$N"); do
      ns=$(taskset -c "$CPU" "$bin" "$n" | awk '{print $NF}')
      if [ -z "$min" ] || [ "$ns" -lt "$min" ]; then min=$ns; fi
    done
    ins=$(perf stat -x, -e instructions:u taskset -c "$CPU" "$bin" "$n" 2>&1 >/dev/null | awk -F, '/instructions/{print $1}')
    printf 'run\t%s\t%s\t%s\t%s\t%s\n' "$exe" "$be" "$n" "$((min / 1000000))" "${ins:-NA}"
  done
  cmp -s "$T/lean.out" "$T/hpl.out" || { echo "CHECKSUM MISMATCH $exe: lean=$(cat $T/lean.out) hpl=$(cat $T/hpl.out)" >&2; exit 1; }
  for be in hpl lean; do
    perf record -q -e instructions:u -o "$T/perf.data" taskset -c "$CPU" "$be/.lake/build/bin/$exe" "$n" >/dev/null 2>&1
    perf report -i "$T/perf.data" --stdio --no-children --sort symbol 2>/dev/null | awk -v p="$exe" -v b="$be" '/^ +[0-9.]+%/{r++; if(r<=5) printf "top\t%s\t%s\t%d\t%s\t%s\n", p, b, r, $3, $1}'
  done
done
