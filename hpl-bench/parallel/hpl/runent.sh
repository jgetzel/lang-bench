#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
. bench/hplcc.sh
lake build leaner >&2
REPS=${REPS:-5}; THREADS=${THREADS:-"1 4 8"}; NS=${NS:-"1000 10000 100000 1000000 4000000"}; FR=${FRAMES:-0}
O=.lake/parbench; mkdir -p $O
export LEAN_PATH=$PWD/$O
lean -o $O/LeanerPar.olean -c $O/LeanerPar.c LeanerPar.lean
leanc -O3 -c $O/LeanerPar.c -o $O/LeanerPar.o
.lake/build/bin/leaner bench/parallel/hpl/ParEnt.lean -o $O/ent.c --decl integrateS --decl integrateP --decl run --decl gen --decl checksum --decl bounce --decl upd 2>/dev/null
leanc -O3 -c $O/ent.c -o $O/ent.o; leanc $O/ent.o $O/LeanerPar.o -o $O/ent
for n in $NS; do
  FRAMES=$FR; [ "$FRAMES" -gt 0 ] || FRAMES=$((200000000 / n)); [ "$FRAMES" -ge 10 ] || FRAMES=10
  declare -A best=(); want=""
  for _ in $(seq "$REPS"); do
    for k in "ser 1" $(for t in $THREADS; do echo "par_$t"; done); do
      k=${k/_/ }; read -r impl t <<<"$k"
      read -r ck ns <<<"$(HPL_THREADS=$t LEAN_NUM_THREADS=$t $O/ent $impl "$n" "$FRAMES")"
      want=${want:-$ck}; [ "$ck" = "$want" ] || { echo "parent: checksum mismatch n=$n $impl $t: $ck vs $want" >&2; exit 1; }
      if [ -z "${best[$k]:-}" ] || [ "$ns" -lt "${best[$k]}" ]; then best[$k]=$ns; fi
    done
  done
  for k in "${!best[@]}"; do
    read -r impl t <<<"$k"
    r=$(HPL_THREADS=$t LEAN_NUM_THREADS=$t perf stat -x, -e instructions:u,task-clock $O/ent $impl "$n" "$FRAMES" 2>&1 >/dev/null)
    i=$(grep instructions <<<"$r" | cut -d, -f1); c=$(grep task-clock <<<"$r" | cut -d, -f1)
    printf 'parent\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$n" "$impl" "$t" "$((${best[$k]} / FRAMES))" "$((i / FRAMES))" "$(awk -v c="$c" -v f="$FRAMES" 'BEGIN{printf "%d", c * 1e6 / f}')" "$want"
  done | sort -k3,3 -k4,4n
  unset best
done
