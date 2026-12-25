#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
. bench/hplcc.sh
lake build leaner >&2
REPS=${REPS:-5}; THREADS=${THREADS:-"1 12"}
O=.lake/fpbench; rm -rf $O; mkdir -p $O
export LEAN_PATH=$PWD/$O
lean -R library -o $O/LeanerPar.olean -c $O/LeanerPar.c library/LeanerPar.lean
leanc -O3 -c $O/LeanerPar.c -o $O/LeanerPar.o
.lake/build/bin/leaner bench/parallel/fp/FpHpl.lean -o $O/hpl.c --runtime lean 2>$O/hpl.log || { cat $O/hpl.log >&2; exit 1; }
leanc -O3 -c $O/hpl.c -o $O/hpl.o; leanc $O/hpl.o $O/LeanerPar.o -o $O/hpl
for k in matmul-j nbody-update sha-load; do
  declare -A best=(); want=
  for _ in $(seq "$REPS"); do
    for t in $THREADS; do
      read -r ck ns <<<"$(HPL_THREADS=$t LEAN_NUM_THREADS=$t $O/hpl $k)"
      [ -z "$want" ] && want=$ck
      [ "$ck" = "$want" ] || { echo "fp: checksum mismatch $k t=$t" >&2; exit 1; }
      if [ -z "${best[$t]:-}" ] || [ "$ns" -lt "${best[$t]}" ]; then best[$t]=$ns; fi
    done
  done
  for t in $THREADS; do printf 'fp\t%s\t%s\t%s\t%s\n' "$k" "$t" "${best[$t]}" "$want"; done
done
