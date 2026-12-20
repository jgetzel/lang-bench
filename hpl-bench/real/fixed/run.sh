#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
. ../../../bench/hplcc.sh; hpl_fresh ../lean ../hpl lean hpl
CPU=${CPU:-$(taskset -pc $$ | sed 's/.*: //; s/.*[,-]//')}
if [ -z "${NOBUILD:-}" ]; then for d in ../lean ../hpl lean hpl; do (cd $d && lake build >&2); done; cargo build --release --manifest-path ../rust/Cargo.toml >&2; fi
SPECS="dijkstra:40000 bytecodevm:300000 csv:500000 kruskal:300000"
T=${TMPDIR:-/tmp}/fixed.$$; mkdir -p "$T"; trap 'rm -rf "$T"' EXIT
declare -A BIN=([lean-orig]=../lean/.lake/build/bin [hpl-orig]=../hpl/.lake/build/bin [lean-fixed]=lean/.lake/build/bin [hpl-fixed]=hpl/.lake/build/bin [rust]=../rust/target/release)
declare -A I
for spec in $SPECS; do
  IFS=: read -r exe n <<<"$spec"
  for v in lean-orig hpl-orig lean-fixed hpl-fixed rust; do
    b=${BIN[$v]}/$exe
    taskset -c "$CPU" "$b" "$n" | awk '{$NF=""; print}' > "$T/$v.out"
    cmp -s "$T/lean-orig.out" "$T/$v.out" || { echo "OUTPUT MISMATCH $exe: lean-orig vs $v" >&2; diff "$T/lean-orig.out" "$T/$v.out" | head -5 >&2; exit 1; }
    I[$v]=$(perf stat -x, -e instructions:u taskset -c "$CPU" "$b" "$n" 2>&1 >/dev/null | awk -F, '/instructions/{print $1}')
    printf 'fixed\t%s\t%s\t%s\t%s\n' "$exe" "$v" "$n" "${I[$v]}"
  done
  printf 'ratio\t%s\t%.2f\t%.2f\t%.2f\t%.2f\n' "$exe" "$(bc -l <<<"${I[hpl-orig]}/${I[rust]}")" "$(bc -l <<<"${I[hpl-fixed]}/${I[rust]}")" \
    "$(bc -l <<<"${I[hpl-fixed]}/${I[hpl-orig]}")" "$(bc -l <<<"${I[lean-fixed]}/${I[rust]}")"
  perf record -q -e instructions:u -o "$T/perf.data" taskset -c "$CPU" "${BIN[hpl-fixed]}/$exe" "$n" >/dev/null 2>&1
  perf report -i "$T/perf.data" --stdio --no-children --sort symbol 2>/dev/null | awk -v p="$exe" '/^ +[0-9.]+%/{k++; if(k<=3) printf "top\t%s\thpl-fixed\t%d\t%s\t%s\n", p, k, $3, $1}'
done
