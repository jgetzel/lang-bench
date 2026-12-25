#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
. bench/hplcc.sh
B=${B:-.lake/bench-frozen}; rm -rf "$B"; mkdir -p "$B"
LIB=$(lean --print-prefix)/lib/lean
lean -R library -o "$B/LeanerPar.olean" -c "$B/LeanerPar.c" library/LeanerPar.lean; leanc -O3 -c "$B/LeanerPar.c" -o "$B/LeanerPar.o"
export LEAN_PATH="$B"
lean -c "$B/ref.c" bench/parallel/frozen/Frozen.lean
.lake/build/bin/leaner bench/parallel/frozen/Frozen.lean -o "$B/hpl.c" --runtime lean 2>"$B/hpl.log" || { cat "$B/hpl.log" >&2; exit 1; }
for v in ref hpl; do leanc -O3 -c "$B/$v.c" -o "$B/$v.o"; leanc "$B/$v.o" "$B/LeanerPar.o" "$LIB/libmimalloc_paranoid.a" -o "$B/$v"; done
m() { HPL_THREADS=1 perf stat -x, -e instructions:u "$@" 2>&1 >/dev/null | awk -F, '/instructions/{print $1}'; }
echo "variant mode instructions:u (HPL_THREADS=1)"
for v in ref hpl; do
  s=$(m "$B/$v" setup); fs=$(m "$B/$v" frozenSetup)
  c=$(m "$B/$v" counted); f=$(m "$B/$v" frozen)
  echo "$v counted total=$c setup=$s loop=$((c - s))"
  echo "$v frozen total=$f setup=$fs loop=$((f - fs))"
done
