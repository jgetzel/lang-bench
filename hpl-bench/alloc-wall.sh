#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD; RUNS=${RUNS:-7}
lake build leaner > /dev/null
. bench/hplcc.sh
OUT=${OUT:-$ROOT/.alloc-wall}; mkdir -p "$OUT"
declare -A ARGS=([rbtree]=4200000 [nqueens]=13 [cfold]=20 [deriv]=10 [json]=500000 [binarytrees]=18)
declare -A SHA=([rbtree]=f52a268554b60f60dd84ec62ff997da7e60e39b4671189bb8ed6b5cb0b01d13a [nqueens]=eae643511b97dc0b433fa0f027cbb9b17008754b3701c98ef5bc02dc697ae2c3
  [cfold]=0e038ab6ade055e804defde3964089b402ca17170e264b5918b07bece2ffa061 [deriv]=a890f13e09ee97ef41bd412254e1c823fe4c571fe3001aca8a4c5eec05c83bdb
  [json]=874685a58d087bf0faf034fe2a32786c14d10b464cd5777ab981209c1bab2dc9 [binarytrees]=a30935fe7dfa41e5b51d1774c123b9a242a0dea7c96291c41f8539d5c3d03b75)
progs=("$@"); [ $# -gt 0 ] || progs=(rbtree nqueens cfold deriv json binarytrees)
for p in "${progs[@]}"; do for a in mimalloc hpl; do
  b=$OUT/$p-$a
  LEAN_PATH=$ROOT/.lake/build/lib/lean .lake/build/bin/leaner bench/alloc-wall/$p.lean -o $b.c --runtime leaner -Z allow-rt --allocator $a > $b.log 2>&1 || { echo "alloc-wall: hpl failed on $p $a"; tail -3 $b.log; exit 1; }
  leanc -O3 -DNDEBUG -c $b.c -o $b.o >> $b.log 2>&1 && leanc $b.o -o $b >> $b.log 2>&1 || { echo "alloc-wall: leanc failed on $p $a"; tail -3 $b.log; exit 1; }
done; done
ulimit -S -s 1048576
for p in "${progs[@]}"; do
  for a in mimalloc hpl; do
    b=$OUT/$p-$a; n=${ARGS[$p]}
    ok=ok; [ "$($b $n | sha256sum | cut -d' ' -f1)" = "${SHA[$p]}" ] || ok=BAD
    : > $b.walls; : > $b.sys
    for _ in $(seq "$RUNS"); do
      s=$(date +%s%N); python3 bench/rusage.py $b.ru $b $n > /dev/null; e=$(date +%s%N)
      echo $(( (e - s) / 1000000 )) >> $b.walls; read -r sy rss flt < $b.ru; echo $sy >> $b.sys
    done
    strace -f -o $b.strace $b $n > /dev/null 2>&1; sc=$(grep -cE '^[0-9]+ +[a-z_0-9]+\(' $b.strace)
    med() { sort -n "$1" | sed -n "$(( (RUNS + 1) / 2 ))p"; }
    echo "alloc-wall prog=$p alloc=$a wall_ms=$(med $b.walls) walls=$(tr '\n' , < $b.walls) sys_ms=$(med $b.sys) max_rss_kb=$rss minor_faults=$flt syscalls=$sc output=$ok load=$(cut -d' ' -f1 /proc/loadavg)"
  done
done
