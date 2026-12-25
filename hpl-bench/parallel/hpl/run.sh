#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
. bench/hplcc.sh
[ -z "${INSTR:-}" ] || . bench/hwc.sh
lake build leaner >&2
REPS=${REPS:-5}; THREADS=${THREADS:-"1 2 4 8 16"}
O=.lake/parbench; rm -rf $O; mkdir -p $O
export LEAN_PATH=$PWD/$O
lean -R library -o $O/LeanerPar.olean -c $O/LeanerPar.c library/LeanerPar.lean
leanc -O3 -c $O/LeanerPar.c -o $O/LeanerPar.o
lean -c $O/ref.c bench/parallel/hpl/ParHpl.lean
.lake/build/bin/leaner bench/parallel/hpl/ParHpl.lean -o $O/hpl.c --runtime lean --decl matmul --decl mapHeavy 2>$O/hpl.log || { cat $O/hpl.log >&2; exit 1; }
for v in ref hpl; do leanc -O3 -c $O/$v.c -o $O/$v.o; leanc $O/$v.o $O/LeanerPar.o -o $O/$v; done
.lake/build/bin/leaner bench/parallel/hpl/ParHpl.lean -o $O/hplm.c --runtime lean --decl matmul --decl mapHeavy --decl main 2>$O/hplm.log \
  || { grep -v ': note:' $O/hplm.log >&2; echo "par: hpl refused ParHpl (with main)" >&2; exit 1; }
leanc -O3 -DNDEBUG -c $O/hplm.c -o $O/hplm.o; leanc $O/hplm.o $O/LeanerPar.o -o $O/hplm
for t in $THREADS; do
  .lake/build/bin/leaner bench/parallel/hpl/ParHpl.lean -o $O/hplrt$t.c --decl matmul --decl mapHeavy --decl main --runtime leaner -Z allow-rt \
    --threads $((t - 1)) 2>$O/hplrt$t.log || { grep -v ': note:' $O/hplrt$t.log >&2; echo "par: leaner --runtime leaner refused ParHpl" >&2; exit 1; }
  leanc -O3 -DNDEBUG -c $O/hplrt$t.c -o $O/hplrt$t.o; leanc $O/hplrt$t.o $O/LeanerPar.o -o $O/hplrt$t
done
run() {
  case $1 in hpl|hplm) echo env HPL_THREADS=$2 LEAN_NUM_THREADS=$2 $O/$1 $3;; hplrt) echo $O/hplrt$2 $3;; c) echo $O/c $3 $2;; esac
}
if [ -n "${INSTR:-}" ]; then
  for kern in matmul map; do
    read -r want _ < <($O/ref $kern)
    for impl in hplm hplrt; do for t in $THREADS; do
      read -r ck _ < <($(run $impl $t $kern))
      [ "$ck" = "$want" ] || { echo "par: checksum mismatch $kern $impl $t: $ck vs $want (Lean's build)" >&2; exit 1; }
      i=$(hwc_run $(run $impl $t $kern) | cut -d' ' -f2)
      printf 'parinstr\t%s\t%s\t%s\t%s\t%s\n' "$kern" "$impl" "$t" "$i" "$want"
    done; done
  done
  exit 0
fi
leanc -O3 -DNDEBUG bench/parallel/c/par.c -o $O/c -lm -lpthread
waitload() {
  local w=0 l
  while l=$(cut -d' ' -f1 /proc/loadavg); awk -v l="$l" -v m="${LOAD_MAX:-2}" 'BEGIN { exit !(l >= m) }' && [ $w -lt "${LOAD_WAIT:-600}" ]; do
    sleep 5; w=$((w + 5))
  done
  printf 'parload\t%s\t%s\t%s\t%s\n' "$1" "$2" "$l" "$w"
}
declare -A best
for kern in matmul map; do
  read -r want _ < <($O/ref $kern)
  for r in $(seq "$REPS"); do
    waitload "$kern" "$r"
    for t in $THREADS; do
      for impl in hpl hplm hplrt c; do
        out=$($(run $impl $t $kern))
        read -r ck ns <<<"$out"
        [ "$ck" = "$want" ] || { echo "par: checksum mismatch $kern $impl $t: $ck vs $want (Lean's build)" >&2; exit 1; }
        k="$kern $impl $t"
        if [ -z "${best[$k]:-}" ] || [ "$ns" -lt "${best[$k]}" ]; then best[$k]=$ns; fi
      done
    done
  done
  for impl in hpl hplm hplrt c; do for t in $THREADS; do printf 'par\t%s\t%s\t%s\t%s\t%s\n' "$kern" "$impl" "$t" "${best[$kern $impl $t]}" "$want"; done; done
done
