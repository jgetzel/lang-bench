#!/usr/bin/env bash
. "$(dirname "$0")/../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
. ../bench/hplcc.sh; hpl_fresh lean hpl
. ./hwc.sh
BACKENDS=${BACKENDS:-lean rust}
N=${N:-5}
if [ -z "${NOBUILD:-}" ]; then
  (cd lean && lake build) >&2
  [[ " $BACKENDS " != *" hpl "* ]] || (cd hpl && lake build) >&2
  (cd rust && cargo build --release) >&2
fi
SPECS="nbody:5000000 parser:10000000 sha256:16777216 hashmap:10000000 matmul:512 qsort:1000000 binarytrees:16 spectral:1000 persistent:1000000 tokenizer:2000000 prefix:16777216 pipeline:1000000 zipdot:1000000"
CPU=${CPU:-$(taskset -pc $$ | sed 's/.*: //; s/.*[,-]//')}
EV=instructions:u,cycles:u,branches:u,branch-misses:u,cache-misses:u
date=$(date +%F)
if [ -n "${GATE_COMMIT:-}" ]; then commit=$GATE_COMMIT; dirty=${GATE_DIRTY:-0}
else commit=$(git rev-parse --short=10 HEAD); dirty=0; [ -n "$(git status --porcelain -- .. ':!bench/history.tsv')" ] && dirty=1; fi
H=history.tsv
[ -s $H ] || printf 'commit\tdate\tdirty\tbench\tbackend\tn\tms\tinstructions\tcycles\tbranches\tbranch_misses\tcache_misses\tsys_ms\tmax_rss_kb\tminor_faults\tl1d_misses\tllc_misses\n' > $H
for spec in $SPECS; do
  name=${spec%%:*}; n=${spec##*:}
  [ $# -eq 0 ] || [[ " $* " == *" $name "* ]] || continue
  for be in $BACKENDS; do
    bin=$be/.lake/build/bin/$name; [ $be = rust ] && bin=rust/target/release/$name
    min=""
    for _ in $(seq "$N"); do
      out=$(taskset -c "$CPU" "$bin" "$n") || { echo "measure: $bin $n exited $?; fix it before measuring" >&2; exit 1; }
      read -r ck ns <<<"$out"
      [ "$be" = "${BACKENDS%% *}" ] && [ -z "$min" ] && sum=$ck
      [ "$ck" = "$sum" ] || { echo "measure: checksum mismatch $name/$be: $ck, Lean printed $sum; fix the build before measuring" >&2; exit 1; }
      if [ -z "$min" ] || [ "$ns" -lt "$min" ]; then min=$ns; fi
    done
    ctr="NA NA NA NA NA"
    if out=$(perf stat -x, -e $EV taskset -c "$CPU" "$bin" "$n" 2>&1 >/dev/null) \
       && [ "$(grep -c ',,.*:u,' <<<"$out")" -eq 5 ] && ! grep -q 'not supported\|<not' <<<"$out"; then
      ctr=$(awk -F, '/:u,/{printf "%s ", $1}' <<<"$out")
    else echo "perf unavailable for $name/$be; counters NA" >&2; fi
    ru=$(mktemp); python3 -I rusage.py "$ru" taskset -c "$CPU" "$bin" "$n" >/dev/null; rusu=$(<"$ru"); rm -f "$ru"
    hw=($(hwc_run taskset -c "$CPU" "$bin" "$n"))
    row=$(awk -v c="$commit" -v d="$date" -v dy="$dirty" -v b="$name" -v be="$be" -v n="$n" -v ns="$min" -v ctr="$ctr" -v ru="$rusu" -v l1="${hw[2]}" -v llc="${hw[3]}" \
      'BEGIN{split(ctr,a," "); split(ru,r," "); printf "%s\t%s\t%s\t%s\t%s\t%s\t%.1f\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s", c,d,dy,b,be,n,ns/1e6,a[1],a[2],a[3],a[4],a[5],r[1],r[2],r[3],l1,llc}')
    echo "$row"
    echo "hw bench=$name backend=$be n=$n ms=$(awk -v ns="$min" 'BEGIN{printf "%.1f", ns / 1e6}') $(hwc_line "${hw[@]}")"
    [ -n "${NOLOG:-}" ] || [ $be = hpl ] || echo "$row" >> $H
  done
done
