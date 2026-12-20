#!/usr/bin/env bash
set -uo pipefail
O=$(cd "${1:?usage: bench/community/breadth/hex-all-icount.sh OUT}" && pwd); T=$(mktemp -d)
for c in "HexNttBench 16 2" "HexNttBench 12 40" "HexModMulBench 100000000" "HexGF2Bench 3000 1" "HexGF2Bench 64 400" \
    "HexMatBench 200 1" "HexMatBench 24 400" "HexLLLBench 40 60" "HexLLLBench 12 30"; do
  set -- $c; d=$1; shift
  for v in lean hpl; do
    perf stat -x, -e instructions:u -o "$T/$v.perf" "$O/$v/.lake/build/bin/bench_$d" "$@" > "$T/$v.out" 2>&1
  done
  li=$(grep instructions "$T/lean.perf" | cut -d, -f1); hi=$(grep instructions "$T/hpl.perf" | cut -d, -f1)
  eq=$(cmp -s "$T/lean.out" "$T/hpl.out" && echo equal || echo different)
  printf 'icount\t%s %s\t%s\t%s\t%s\t%s\n' "$d" "$*" "$li" "$hi" "$(awk -v a="$li" -v b="$hi" 'BEGIN{printf "%.3f", b/a}')" "$eq"
done
echo "icount: scratch files in $T" >&2
