#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/../.."
. bench/hplcc.sh
lake build leaner LeanerSimd >&2
O=.lake/simdbench; rm -rf $O; mkdir -p $O
export LEAN_PATH=$PWD/$O
N=${N:-5}; M=${MARCH:-}
lean -o $O/LeanerSimd.olean -c $O/LeanerSimd.c LeanerSimd.lean
leanc -O3 $M -c $O/LeanerSimd.c -o $O/LeanerSimd.o
lean -c $O/ref.c bench/simd/Simd.lean
.lake/build/bin/leaner bench/simd/Simd.lean -o $O/hpl.c --decl dot --decl matmul 2>/dev/null
for v in ref hpl; do leanc -O3 $M -c $O/$v.c -o $O/$v.o; leanc $O/$v.o $O/LeanerSimd.o -o $O/$v; done
rustc -O ${M:+-C target-cpu=native} bench/simd/simd.rs -o $O/rust 2>&1 | head
for spec in dot:1048576 matmul:512; do
  k=${spec%%:*}; n=${spec##*:}; sum=""
  for be in ref hpl rust; do
    min=""
    for _ in $(seq "$N"); do
      read -r ck ns <<<"$(${CPU:+taskset -c $CPU} $O/$be $k $n)"
      [ -z "$sum" ] && sum=$ck
      [ "$ck" = "$sum" ] || { echo "simd: checksum mismatch $k/$be: $ck vs $sum" >&2; exit 1; }
      if [ -z "$min" ] || [ "$ns" -lt "$min" ]; then min=$ns; fi
    done
    ins=NA
    pi() { perf stat -x, -e instructions:u $O/$be $k $n $1 2>&1 >/dev/null | awk -F, '/instructions/{print $1}'; }
    if a=$(pi "") && b=$(pi 0) && [[ $a =~ ^[0-9]+$ && $b =~ ^[0-9]+$ ]]; then ins=$((a - b)); fi
    printf 'simd\t%s\t%s\t%s\t%s\t%s\t%s\n' "$k" "$be" "$n" "$sum" "$min" "$ins"
  done
done
