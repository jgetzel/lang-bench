#!/usr/bin/env bash
set -euo pipefail
mode=$1; out=$(realpath -m "$2")
SPECS="real:json:20000 real:regex:3000 real:interp:12 real2:formula:1000 real2:syncpull:50000 real2:import:300 real2:json:3000 real2:lift:300000"
if [ "$mode" = build ]; then
  cd "$(dirname "$0")/.."; . bench/hplcc.sh
  for v in default nn; do
    for d in real real2; do
      rm -rf bench/$d/hpl/.lake/build
      k=(); [ $v != nn ] || k=(-Kargs="-Z disable=native,namerules")
      (cd bench/$d/hpl && lake build -R "${k[@]}") >&2
      mkdir -p "$out/$v/$d"; cp bench/$d/hpl/.lake/build/bin/* "$out/$v/$d/"
    done
  done
else
  N=${N:-7}; CPU=${CPU:-$(taskset -pc $$ | sed 's/.*: //; s/.*[,-]//')}
  echo "# load $(cut -d' ' -f1-3 /proc/loadavg) at start, cpu $CPU, commit $(cat "$out/COMMIT" 2>/dev/null || echo ?)"
  printf 'suite\tprogram\tn\tdefault_ms\tno_native_ms\tload_start\tload_end\toutput_default_vs_nn\n'
  for spec in $SPECS; do
    IFS=: read -r d exe n <<<"$spec"
    md=""; mn=""
    for _ in $(seq 120); do awk -v m="${LOADMAX:-2}" '{exit !($1<m)}' /proc/loadavg && break; sleep 5; done
    l0=$(cut -d' ' -f1 /proc/loadavg)
    a=$(taskset -c "$CPU" "$out/default/$d/$exe" "$n" | cksum); b=$(taskset -c "$CPU" "$out/nn/$d/$exe" "$n" | cksum)
    [ "$a" = "$b" ] && same=same || same=DIFFERENT
    for _ in $(seq "$N"); do
      for v in default nn; do
        s=$(date +%s%N); taskset -c "$CPU" "$out/$v/$d/$exe" "$n" >/dev/null; e=$(date +%s%N); ms=$(( (e - s) / 1000000 ))
        if [ $v = default ]; then [ -z "$md" ] || [ $ms -lt $md ] && md=$ms; else [ -z "$mn" ] || [ $ms -lt $mn ] && mn=$ms; fi
      done
    done
    l1=$(cut -d' ' -f1 /proc/loadavg)
    printf 'bench/%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$d" "$exe" "$n" "$md" "$mn" "$l0" "$l1" "$same"
  done
  echo "# load $(cut -d' ' -f1-3 /proc/loadavg) at end"
fi
