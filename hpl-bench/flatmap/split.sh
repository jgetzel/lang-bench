#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/../.."; R=$PWD
. bench/hplcc.sh
lake build leaner >&2
HPL=$R/.lake/build/bin/leaner; P=$R/bench/flatmap/lean/parts
CPU=${CPU:-$(taskset -pc $$ | sed 's/.*: //; s/.*[,-]//')}
THRESH=${THRESH-0 20 36}
TWO="two-abi two-copies two-hpli two-rule $(printf 'two-rule-t%s ' $THRESH)"
W=$R/.lake/flatsplit; rm -rf "$W"; mkdir -p "$W"
cc1() { leanc -O3 -DNDEBUG -c "$1" -o "${1%.c}.o"; }
build() {
  local prog=$1 lib=$2 mainpart=$3 imports=$4 d=$W/$1; mkdir -p "$d/o"; cd "$d"
  { printf '%s\n' "$imports"; cat "$P/$lib.lean"; } > "$lib.lean"
  { printf '%s\nimport %s\n' "$imports" "$lib"; cat "$P/$mainpart.lean"; } > Main2.lean
  { printf '%s\n' "$imports"; cat "$P/$lib.lean" "$P/$mainpart.lean"; } > One.lean
  export LEAN_PATH=$d/o
  lean -o "o/$lib.olean" -c lib.lean.c "$lib.lean"; lean -c main.lean2.c Main2.lean
  "$HPL" "$lib.lean" -o lib.hpl.c 2> lib.notes
  "$HPL" Main2.lean -o main.two-abi.c -Z disable=clone 2> two-abi.notes
  "$HPL" Main2.lean -o main.two-copies.c 2> two-copies.notes
  mkdir -p hpli; cp lib.hpl.hpli "hpli/$lib.hpli"
  "$HPL" Main2.lean -o main.two-hpli.c -Z disable=clone --explain --hpli hpli 2> two-hpli.notes
  "$HPL" Main2.lean -o main.two-rule.c --explain --hpli hpli 2> two-rule.notes
  for t in $THRESH; do "$HPL" Main2.lean -o main.two-rule-t$t.c --explain --hpli hpli -Z clone-threshold=$t 2> two-rule-t$t.notes; done
  "$HPL" One.lean -o main.one.c 2> one.notes
  "$HPL" One.lean -o main.one-noinline.c -Z disable=inline --split 8 2> one-noinline.notes
  for c in lib.lean.c lib.hpl.c main.*.c; do cc1 "$c"; done
  leanc main.lean2.o lib.lean.o -o lean2
  for v in $TWO; do leanc main.$v.o lib.hpl.o -o $v; done
  leanc main.one.o -o one; leanc main.one-noinline*.o -o one-noinline
  cd "$R"
}
run() {
  local d=$W/$1 v=$2 n=$3
  timeout 600 taskset -c "$CPU" "$d/$v" "$n" | awk '{$NF=""; print}' > "$d/out"
  [ "$v" = lean2 ] && cp "$d/out" "$d/ref.$n"
  cmp -s "$d/ref.$n" "$d/out" || { echo "OUTPUT MISMATCH $1 $v n=$n" >&2; exit 1; }
  local ins; ins=$(perf stat -x, -e instructions:u taskset -c "$CPU" "$d/$v" "$n" 2>&1 >/dev/null | awk -F, '/instructions/{print $1}')
  printf 'split\t%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$v" "$n" "$ins" "$(cat "$d"/main.$v.c "$d"/main.$v.part*.c 2>/dev/null | wc -c)" "$(size "$d/$v" | awk 'NR==2{print $1}')"
}
build hashmap FlatU64 HashMapMain ""
build csv FlatMap CsvMain "import Std.Data.HashMap"
for prog in hashmap csv; do
  n=${N_hashmap:-10000000}; s=${S_hashmap:-20000}; [ $prog = csv ] && { n=${N_csv:-500000}; s=${S_csv:-2000}; }
  for v in lean2 one one-noinline $TWO; do
    run $prog $v $s; [ $v = two-abi ] || run $prog $v $n
  done
done
