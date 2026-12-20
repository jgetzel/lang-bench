#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
REPS=${REPS:-5}; THREADS=${THREADS:-"0 1 2 4 8 16"}
(cd lean && lake build) >&2
(cd rust && cargo build --release) >&2
mkdir -p build && leanc -O3 -DNDEBUG c/par.c -o build/par_c -lm -lpthread
declare -A best ck
for kern in matmul map; do
 for rep in $(seq $REPS); do
  for t in $THREADS; do
   for lang in lean rust c; do
    case $lang in lean) bin=lean/.lake/build/bin/par;; rust) bin=rust/target/release/par;; c) bin=build/par_c;; esac
    read -r c ns < <(LEAN_NUM_THREADS=$([ $t = 0 ] && echo 1 || echo $t) $bin $kern $t)
    key="$kern $lang $t"
    [ -z "${ck[$kern]:-}" ] && ck[$kern]=$c
    [ "$c" = "${ck[$kern]}" ] || { echo "CHECKSUM MISMATCH $key: $c vs ${ck[$kern]}" >&2; exit 1; }
    if [ -z "${best[$key]:-}" ] || [ "$ns" -lt "${best[$key]}" ]; then best[$key]=$ns; fi
   done
  done
 done
done
load=$(cut -d' ' -f1 /proc/loadavg)
for kern in matmul map; do for lang in lean rust c; do for t in $THREADS; do
  echo "$kern $lang $t ${best[$kern $lang $t]} ${ck[$kern]} load_end=$load"
done; done; done
