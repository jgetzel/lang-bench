#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/../.."
F1=${F1:-100}; F2=${F2:-300}; T=.lake/fgame; nb=
. bench/hwc.sh
for K in ${@:-1000 10000 100000}; do
  recs=$(NOBUILD=$nb bench/fgame/run.sh "$K" "$F2"); nb=1
  while read -r _ v b _ _ p50 mx _ ns _; do
    v=${v#*=}; b=${b#*=}
    r1=($(hwc_run $T/$v-$b "$K" "$F1")); r2=($(hwc_run $T/$v-$b "$K" "$F2")); i1=${r1[1]}; i2=${r2[1]}
    [[ "$i1" =~ ^[0-9]+$ && "$i2" =~ ^[0-9]+$ ]] || { echo "measure: perf gave no instruction count for $T/$v-$b; run inside the nix shell of the header (perf_event_paranoid <= 2)" >&2; exit 2; }
    echo "fgame measure variant=$v backend=$b balls=$K instr_per_step=$(( (i2 - i1) / (F2 - F1) )) $p50 $mx $ns"
    d=(); for j in 0 1 2 3 4 5; do if [[ "${r1[j]}${r2[j]}" =~ ^[0-9]+$ ]]; then d[j]=$(( (r2[j] - r1[j]) / (F2 - F1) )); else d[j]=NA; fi; done
    echo "fgame hw bench=fgame_$v backend=$b n=$K ms=$(awk -v n="${ns#*=}" 'BEGIN{printf "%.3f", n / 1e6}') $(hwc_line "${d[@]}" "${r2[6]}")"
  done <<<"$recs"
done
