#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/../.."
N=${1:-20000}; F1=${F1:-500}; F2=${F2:-1500}
RUNS=${RUNS:-5} bench/game2/run.sh "$N" 3000
for v in ref hpl; do
  l=${v/ref/lean}
  for F in $F1 $F2; do
    perf stat -x, -e instructions:u .lake/game2/game2-$v $l $N $F 2>&1 >/dev/null | awk -F, '/instructions:u/{print $1}' > .lake/game2/ins.$F
  done
  echo "game2 $l instr_per_frame $(( ($(cat .lake/game2/ins.$F2) - $(cat .lake/game2/ins.$F1)) / (F2 - F1) ))"
  awk -F'[:,]' -v l=$l '{ for (i = 1; i <= NF; i++) { if ($i ~ /memcpy_p50_ns/) m = $(i+1); if ($i ~ /update_p50_ns/) u = $(i+1) } printf "game2 %s boundary_share_pct %.2f\n", l, 100 * m / u }' .lake/game2/$l.json
done
