#!/usr/bin/env bash
. "$(dirname "$0")/../../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/../../.."; ROOT=$PWD
N=${1:-100000}; F1=${F1:-100}; F2=${F2:-300}; THREADS=${THREADS:-0 1 2}
T=$ROOT/.lake/partask; P=$ROOT/bench/parallel/task
export LEAN_PATH=$ROOT/.lake/build/lib/lean${LEAN_PATH:+:$LEAN_PATH}
if [ -z "${NOBUILD:-}" ]; then
  (lake -q build hpl LeanerPar >/dev/null 2>&1 || lake build leaner LeanerPar >&2)
  mkdir -p "$T"
  leanc -c tests/shared/annot_stub.c -o "$T/stub.o"
  leanc -O2 -c "$P/count.c" -o "$T/count.o"
  leanc -O3 -DNDEBUG -c .lake/build/ir/LeanerPar.c -o "$T/LeanerPar.o"
  lean -c "$T/lean.c" "$P/TaskProbe.lean"
  .lake/build/bin/leaner "$P/TaskProbe.lean" -o "$T/hpl.c" -Z allow-boxed 2>"$T/hpl.log" || { grep -v ': note:' "$T/hpl.log" >&2; echo "partask: hpl refused TaskProbe.lean" >&2; exit 1; }
  grep -q '^static [a-z0-9_]* hpl_par_[A-Za-z0-9_]*stepJoin' "$T/hpl.c" || { echo "partask: no join driver for stepJoin in $T/hpl.c" >&2; exit 1; }
  W=(-Wl,--wrap=lean_alloc_small_object_core -Wl,--wrap=lean_alloc_object -Wl,--wrap=lean_copy_sarray -Wl,--wrap=lean_copy_sarray_nonlinear)
  for b in lean hpl; do
    leanc -O3 -DNDEBUG -c "$T/$b.c" -o "$T/$b.o" 2>/dev/null
    leanc "$T/$b.o" "$T/stub.o" "$T/LeanerPar.o" -o "$T/$b"
    leanc "$T/$b.o" "$T/stub.o" "$T/LeanerPar.o" "$T/count.o" "${W[@]}" -o "$T/$b-count"
  done
fi
instr() { perf stat -x, -e instructions:u "$@" 2>&1 >/dev/null | sed -n 's/^\([0-9]*\),.*instructions.*/\1/p'; }
cnt() { "$@" 2>&1 >/dev/null | sed -n 's/^count small=\([0-9]*\) obj=\([0-9]*\) sarray_copies=\([0-9]*\)$/\1 \2 \3/p'; }
ref=$(LEAN_NUM_THREADS=1 "$T/lean" serial "$N" "$F2")
for b in lean hpl; do for m in serial task join; do for t in $THREADS; do
  if [ "$t" = 0 ]; then export LEAN_NUM_THREADS=0 HPL_THREADS=1; else export LEAN_NUM_THREADS=$t HPL_THREADS=$t; fi
  out=$("$T/$b" $m "$N" "$F2")
  [ "${out#* }" = "${ref#* }" ] || { echo "partask: RESULT MISMATCH build=$b mode=$m threads=$t: $out (lean serial: $ref)" >&2; exit 1; }
  i1=$(instr "$T/$b" $m "$N" "$F1"); i2=$(instr "$T/$b" $m "$N" "$F2")
  [[ "$i1$i2" =~ ^[0-9]+$ ]] || { echo "partask: perf gave no instruction count (perf_event_paranoid <= 2, inside the nix shell)" >&2; exit 2; }
  read -r s1 o1 c1 < <(cnt "$T/$b-count" $m "$N" "$F1"); read -r s2 o2 c2 < <(cnt "$T/$b-count" $m "$N" "$F2")
  echo "partask build=$b mode=$m threads=$t n=$N frames=$((F2 - F1)) instr=$((i2 - i1)) small=$((s2 - s1)) obj=$((o2 - o1)) sarray_copies=$((c2 - c1)) result=${out#* }"
done; done; done
