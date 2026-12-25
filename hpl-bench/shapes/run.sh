#!/usr/bin/env bash
set -euo pipefail
json=0; [ "${1:-}" = "--json" ] && json=1
R=$(cd "$(dirname "$0")/../.." && pwd); . "$R/bench/hplcc.sh"; export LEAN_PATH=$R/.lake/build/lib/lean
(cd "$R" && { lake -q build hpl >/dev/null 2>&1 || lake build leaner >&2; })
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; cp "$R/lean-toolchain" "$T"; cd "$T"
leanc -O2 -c "$R/bench/game/cascade.c" -o count.o
ins() { perf stat -x, -e instructions:u "$@" 2>&1 >/dev/null | awk -F, '/instructions/{print $1}'; }
al() { ./shapes-$1 $2 $3 60 2>&1 >/dev/null | sed -n 's/^game frame f=\([0-9]*\) .* allocs=\([0-9]*\) frees=\([0-9]*\) cascade_max=\([0-9]*\).*/\1 \2 \4/p' | awk '$1>=10{a[++m]=$2; if($3>cm)cm=$3} END{asort(a); print a[int((m+1)/2)]+0, cm+0}'; }
for v in ${VARIANTS:-base full}; do
  if [ $v = base ]; then sed '/^-- BEGIN task/,/^-- END task/d; /-- TASK$/d' "$R/bench/shapes/Shapes.lean" > Shapes.lean; modes="${MODES:-flat hof sum option tuple string list tree grid hashmap}"
  else cp "$R/bench/shapes/Shapes.lean" Shapes.lean; modes="flat task"; fi
  lean -c lean.c Shapes.lean
  "$R/.lake/build/bin/leaner" Shapes.lean -o hpl.c --strict 2>hpl.log || { grep -v ': note:' hpl.log >&2; exit 1; }
  for b in lean hpl; do leanc -O3 -DNDEBUG -c $b.c -o $b.o; leanc $b.o -o plain-$b
    leanc $b.o count.o -Wl,--wrap=lean_dec_ref_cold -Wl,--wrap=mi_free -Wl,--wrap=mi_malloc -Wl,--wrap=lean_alloc_small_object_core -Wl,--wrap=lean_io_mono_nanos_now -o shapes-$b; done
  for m in $modes; do
    n1=10000; n2=20000; e1=10000; e2=20000; [ $m = tree ] && { n1=4; n2=6; e1=5461; e2=55987; }
    name=$m; [ $v = full ] && [ $m = flat ] && name=flat+task
    for b in lean hpl; do ./plain-$b $m $n1 30 > sum-$b || { echo "shapes: plain-$b failed (exit $?) mode=$m build=$v" >&2; exit 1; }; done
    cmp -s sum-lean sum-hpl || { echo "shapes: RESULT MISMATCH mode=$m build=$v" >&2; exit 90; }
    for b in hpl lean; do
      set -- $(al $b $m $n1) $(al $b $m $n2)
      j=$(( ($(ins ./plain-$b $m $n2 60) - $(ins ./plain-$b $m $n2 20)) / 40 )); i=$(( j / e2 ))
      awk -v js=$json -v m=$name -v b=$b -v a1=$1 -v a2=$3 -v c=$4 -v i=$i -v j=$j -v e1=$e1 -v e2=$e2 'BEGIN{if (js) printf "{\"bench\":\"shapes\",\"mode\":\"%s\",\"backend\":\"%s\",\"entities\":[%d,%d],\"allocs_step\":[%d,%d],\"allocs_per_entity\":%.2f,\"cascade_max\":%d,\"instr_per_entity_step\":%d,\"instr_step\":%d}\n", m, b, e1, e2, a1, a2, (a2-a1)/(e2-e1), c, i, j
        else printf "shapes mode=%s backend=%s entities=%d,%d allocs_step=%d,%d allocs_per_entity=%.2f cascade_max=%d instr_per_entity_step=%d instr_step=%d\n", m, b, e1, e2, a1, a2, (a2-a1)/(e2-e1), c, i, j}'
    done
  done
done
