#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
json=0; [ "${1:-}" = "--json" ] && { json=1; shift; }
n=${1:-10000000}
. ../../bench/hplcc.sh
(cd ../.. && lake build leaner) >&2
T=../../.lake/iobench; mkdir -p "$T"
DECLS="--decl kernel --decl gen"
leanc -O3 -c ffi.c -o "$T/ffi.o"
lean -c "$T/lean.c" IoBench.lean
../../.lake/build/bin/leaner IoBench.lean -o "$T/hpl.c" $DECLS
for v in lean hpl; do leanc -O3 -c "$T/$v.c" -o "$T/$v.o"; leanc "$T/$v.o" "$T/ffi.o" -o "$T/$v"; done
(cd ../rust && cargo build --release --bin ioloop) >&2
ck0=""
for spec in lean:$T/lean hpl:$T/hpl rust:../rust/target/release/ioloop; do
  l=${spec%%:*}; bin=${spec#*:}; min=""
  for _ in $(seq "${RUNS:-5}"); do
    read -r c ns < <("$bin" "$n")
    [ -z "$ck0" ] && ck0=$c
    [ "$c" = "$ck0" ] || { echo "CHECKSUM MISMATCH: $l printed $c, expected $ck0" >&2; exit 1; }
    if [ -z "$min" ] || [ "$ns" -lt "$min" ]; then min=$ns; fi
  done
  per=$(awk -v t="$min" -v n="$n" 'BEGIN{printf "%.2f", t/n}')
  if [ $json = 1 ]; then printf '{"bench":"io","lang":"%s","n":%s,"checksum":%s,"min_ns":%s,"ns_per_iter":%s}\n' "$l" "$n" "$c" "$min" "$per"
  else echo "io lang=$l n=$n checksum=$c min_ns=$min ns_per_iter=$per"; fi
  eval "t_$l=$min"
done
[ $json = 1 ] && exit 0
echo; echo "| n | Lean ms | hpl ms | Rust ms | hpl/Lean | hpl/Rust |"; echo "|---|---|---|---|---|---|"
awk -v n="$n" -v l="$t_lean" -v h="$t_hpl" -v r="$t_rust" 'BEGIN{printf "| %s | %.1f | %.1f | %.1f | %.2f | %.2f |\n", n, l/1e6, h/1e6, r/1e6, h/l, h/r}'
