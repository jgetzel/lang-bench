#!/usr/bin/env bash
set -u
D=${SS_DIR:-$HOME/lb-slotstate}; N=${N:-300000}; R=${R:-10}
G=$(cd hpl-ship && lake query leanercc 2>/dev/null | tail -1)
export PATH=$G/bin:$PATH LEAN_CC=$G/bin/leaner-cc
for v in A B; do
  leanc -O3 -DNDEBUG -c $D/$v.c -o $D/$v.o && leanc $D/$v.o -o $D/$v.exe || { echo "slotstate: $v did not build"; exit 1; }
done
[ "$($D/A.exe $N | sha256sum)" = "$($D/B.exe $N | sha256sum)" ] || { echo "slotstate: A and B print different output"; exit 1; }
busy() { awk '/^cpu /{print ($2+$3+$4+$7+$8)/100}' /proc/stat; }
echo "slotstate: load_start $(cut -d' ' -f1-3 /proc/loadavg)"
for r in $(seq $R); do for v in A B; do
  b0=$(busy); t0=$(date +%s.%N)
  p=$(perf stat -x, -e instructions:u $D/$v.exe $N 2>&1 >/dev/null | awk -F, '/instructions/{print $1}')
  t1=$(date +%s.%N); b1=$(busy)
  echo "slotstate $v run=$r wall_ms=$(echo "$t0 $t1" | awk '{printf "%.1f", ($2-$1)*1000}') instructions_u=$p ext_load=$(echo "$b0 $b1 $t0 $t1" | awk '{w=$4-$3; printf "%.2f", (($2-$1)-w)/w}')"
done; done
