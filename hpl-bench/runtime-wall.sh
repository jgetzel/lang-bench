#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD; RUNS=${RUNS:-7}
FLAGS_A=${FLAGS_A-}; FLAGS_B=${FLAGS_B-"--runtime leaner"}; NAME_A=${NAME_A:-lean}; NAME_B=${NAME_B:-hpl}
lake build leaner > /dev/null || { echo "runtime-wall: lake build leaner failed"; exit 1; }
. bench/hplcc.sh
OUT=${OUT:-$ROOT/.runtime-wall}; mkdir -p "$OUT"
progs=("$@"); [ $# -gt 0 ] || progs=($(ls -d bench/runtime-wall/*/ | xargs -n1 basename))
med() { sort -n "$1" | sed -n "$(( (RUNS + 1) / 2 ))p"; }
build() {
  local p=$1 b=$3
  LEAN_PATH=$ROOT/.lake/build/lib/lean .lake/build/bin/leaner bench/runtime-wall/$p/Main.lean -o $b.c $2 > $b.log 2>&1 || return 1
  leanc -c bench/runtime-wall/annot_stub.c -o $b.stub.o >> $b.log 2>&1 || return 1
  leanc -O3 -DNDEBUG -c $b.c -o $b.o >> $b.log 2>&1 && leanc $b.o $b.stub.o -o $b >> $b.log 2>&1
}
for p in "${progs[@]}"; do
  d=bench/runtime-wall/$p
  ( . $d/spec; echo "args=$args" > $OUT/$p.spec; echo "sha=$sha256" >> $OUT/$p.spec; echo "stack=${stack_kb:-8192}" >> $OUT/$p.spec )
  args=$(sed -n 's/^args=//p' $OUT/$p.spec); sha=$(sed -n 's/^sha=//p' $OUT/$p.spec); stack=$(sed -n 's/^stack=//p' $OUT/$p.spec)
  eval "args=($args)"
  allow_A=-; allow_B=-; rtn_A=-; rtn_B=-
  for v in A B; do
    eval "fl=\$FLAGS_$v; nm=\$NAME_$v"
    if build $p "$fl" $OUT/$p-$nm; then al=no; else
      case "$fl" in *"--runtime leaner"*) al=yes; build $p "$fl -Z allow-rt" $OUT/$p-$nm || al=FAIL;; *) al=FAIL;; esac
    fi
    [ "$al" != FAIL ] || { echo "runtime-wall prog=$p rt=$nm build=FAIL: $(grep -m1 "error:" $OUT/$p-$nm.log | cut -c1-200)"; continue 2; }
    n=$(grep -oE '^rt n=[0-9]+' $OUT/$p-$nm.log | head -1 | cut -d= -f2)
    case "$fl" in *"--runtime leaner"*) eval "allow_$v=$al; rtn_$v=${n:-0}";; esac
  done
  ( cd $d; ulimit -S -s $stack
    for v in A B; do eval "nm=\$NAME_$v"
      [ "$($OUT/$p-$nm "${args[@]}" | sha256sum | cut -d' ' -f1)" = "$sha" ] && eval "ok_$v=ok" || eval "ok_$v=BAD"
      : > $OUT/$p-$nm.walls; : > $OUT/$p-$nm.rsss
    done
    for _ in $(seq "$RUNS"); do for nm in $NAME_A $NAME_B; do
      b=$OUT/$p-$nm; s=$(date +%s%N); python3 $ROOT/bench/rusage.py $b.ru $b "${args[@]}" > /dev/null; e=$(date +%s%N)
      echo $(( (e - s) / 1000000 )) >> $b.walls; read -r _ r _ < $b.ru; echo "$r" >> $b.rsss
    done; done
    for v in A B; do eval "nm=\$NAME_$v; ok=\$ok_$v; al=\$allow_$v; rn=\$rtn_$v"
      b=$OUT/$p-$nm; read -r sy rss flt < $b.ru
      ins=$(perf stat -x, -e instructions:u $b "${args[@]}" 2>&1 >/dev/null | awk -F, '/instructions/{print $1}')
      echo "runtime-wall prog=$p rt=$nm wall_ms=$(med $b.walls) walls=$(tr '\n' , < $b.walls) instr_u=${ins:-NA} max_rss_kb=$(med $b.rsss) rsss=$(tr '\n' , < $b.rsss) sys_ms=$sy minor_faults=$flt output=$ok allow_rt=$al rt_records=$rn load=$(cut -d' ' -f1 /proc/loadavg)"
    done )
done
