#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
ROUNDS=${ROUNDS:-3}
lake build >&2; gcc -O3 -o break_c break.c -lpthread -lm
declare -A best ck
cells=()
for k in 0 4 16 64; do for n in 16 64 256 1024 4096 16384 65536 262144; do cells+=("sweep $n $k"); done; done
for n in 100 1000 10000 100000; do cells+=("cheap $n 1"); done
for n in 100 1000 10000; do cells+=("parse $n 1"); done
for n in 16 64 256 1024; do cells+=("nbody $n 1"); done
for round in $(seq $ROUNDS); do
 for cell in "${cells[@]}"; do
  read -r kern n k <<<"$cell"
  for t in 0 4 16; do
   for lang in lean c; do
    [ $lang = c ] && { [ $kern = sweep ] || [ $kern = cheap ]; } || [ $lang = lean ] || continue
    if [ $lang = lean ]; then out=$(LEAN_NUM_THREADS=$([ $t = 0 ] && echo 1 || echo $t) .lake/build/bin/break $kern $t $n $k)
    else out=$(./break_c $kern $t $n $k); fi
    read -r _ _ _ _ _ ns c <<<"$out"
    key="$kern $lang $t $n $k"
    if [ -n "${ck[$kern $n $k]:-}" ] && [ "${ck[$kern $n $k]}" != "$c" ]; then echo "CHECKSUM MISMATCH $key" >&2; exit 1; fi
    ck[$kern $n $k]=$c
    if [ -z "${best[$key]:-}" ] || [ "$ns" -lt "${best[$key]}" ]; then best[$key]=$ns; fi
   done
  done
 done
done
load=$(cut -d' ' -f1 /proc/loadavg)
for key in "${!best[@]}"; do echo "$key ${best[$key]} load_end=$load"; done | sort
