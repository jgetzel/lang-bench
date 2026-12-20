#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
. ../../bench/hplcc.sh; hpl_fresh lean hpl
. ../hwc.sh
N=${N:-5}
CPU=${CPU:-$(taskset -pc $$ | sed 's/.*: //; s/.*[,-]//')}
if [ -z "${NOBUILD:-}" ]; then (cd lean && lake build) >&2; (cd hpl && lake build) >&2; cargo build --release --manifest-path rust/Cargo.toml >&2; fi
SPECS="json:20000:0 regex:3000:0 interp:12:0 dijkstra:40000:1 bytecodevm:300000:1 csv:500000:1 ray:1000:1 kruskal:300000:1 textstats:20000:0 deriv:2000:0 queens:9:0 sim:300000:0 pretty:12:0 rules:300000:0"
T=${TMPDIR:-/tmp}/real3.$$; mkdir -p "$T"; trap 'rm -rf "$T"' EXIT
bin() { case $2 in rust) echo rust/target/release/$1 ;; *) echo $2/.lake/build/bin/$1 ;; esac; }
for spec in $SPECS; do
  IFS=: read -r exe n ns <<<"$spec"
  [[ " ${ONLY:-$exe} " == *" $exe "* ]] || continue
  for be in lean hpl rust; do
    b=$(bin $exe $be)
    taskset -c "$CPU" "$b" "$n" > "$T/$be.raw" || { echo "run: $b $n exited $?" >&2; exit 1; }
    if [ "$ns" = 1 ]; then awk '{$NF=""; print}' "$T/$be.raw" > "$T/$be.out"; else cp "$T/$be.raw" "$T/$be.out"; fi
    min=""
    for _ in $(seq "$N"); do
      s=$(date +%s%N); taskset -c "$CPU" "$b" "$n" >/dev/null; e=$(date +%s%N)
      ms=$(( (e - s) / 1000000 )); if [ -z "$min" ] || [ "$ms" -lt "$min" ]; then min=$ms; fi
    done
    hw=$(hwc taskset -c "$CPU" "$b" "$n"); ins=$(sed 's/.* instructions=\([^ ]*\).*/\1/; s/^NA$//' <<<"$hw")
    printf 'real\t%s\t%s\t%s\t%s\t%s\n' "$exe" "$be" "$n" "$min" "${ins:-NA}"
    echo "hw bench=$exe backend=$be n=$n ms=$min $hw"
    echo "$exe $be $min ${ins:-NA}" >> "$T/rows"
  done
  for be in hpl rust; do
    cmp -s "$T/lean.out" "$T/$be.out" || { echo "OUTPUT MISMATCH $exe: lean vs $be" >&2; diff "$T/lean.out" "$T/$be.out" | head -5 >&2; exit 1; }
  done
  read -r lm li < <(awk -v p="$exe" '$1==p&&$2=="lean"{print $3, $4}' "$T/rows")
  read -r hm hi < <(awk -v p="$exe" '$1==p&&$2=="hpl"{print $3, $4}' "$T/rows")
  read -r rm ri < <(awk -v p="$exe" '$1==p&&$2=="rust"{print $3, $4}' "$T/rows")
  r=$(awk -v h="$hi" -v r="$ri" 'BEGIN{printf "%.2f", h/r}')
  printf 'ratio\t%s\t%s\t%s\t%s\t%s\n' "$exe" "$r" "$(awk -v h="$hi" -v l="$li" 'BEGIN{printf "%.2f", h/l}')" \
    "$(awk -v l="$li" -v r="$ri" 'BEGIN{printf "%.2f", l/r}')" "$(awk -v h="$hm" -v r="$rm" 'BEGIN{printf "%.2f", (r?h/r:0)}')"
  if awk -v r="$r" 'BEGIN{exit !(r>1.5)}'; then
    perf record -q -e instructions:u -o "$T/perf.data" taskset -c "$CPU" "$(bin $exe hpl)" "$n" >/dev/null 2>&1
    perf report -i "$T/perf.data" --stdio --no-children --sort symbol 2>/dev/null | awk -v p="$exe" '/^ +[0-9.]+%/{k++; if(k<=3) printf "top\t%s\thpl\t%d\t%s\t%s\n", p, k, $3, $1}'
  fi
done
