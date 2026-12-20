#!/usr/bin/env bash
. "$(dirname "$0")/../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
. ../bench/hplcc.sh; hpl_fresh lean hpl
(cd lean && lake build) >&2
(cd hpl && lake build) >&2
(cd rust && cargo build --release) >&2
BENCHES="nbody:5000000 parser:10000000 sha256:16777216 hashmap:10000000 matmul:512"
WIDE="qsort:1000000 binarytrees:16 spectral:1000 persistent:1000000 tokenizer:2000000 prefix:16777216 pipeline:1000000 zipdot:1000000"
for table in "$BENCHES" "$WIDE"; do
echo "| benchmark | n | Lean ms | hpl ms | Rust ms | hpl/Lean | hpl/Rust |"
echo "|---|---|---|---|---|---|---|"
for spec in $table; do
  name=${spec%%:*}; n=${spec##*:}
  best() {
    local ck="" min=""
    for _ in 1 2 3 4 5; do
      read -r c ns < <("$1" "$n")
      [ -z "$ck" ] && ck=$c
      [ "$c" = "$ck" ] || { echo "nondeterministic checksum in $1" >&2; exit 1; }
      if [ -z "$min" ] || [ "$ns" -lt "$min" ]; then min=$ns; fi
    done
    echo "$ck $min"
  }
  read -r lc lns < <(best "lean/.lake/build/bin/$name")
  if [ -x "hpl/.lake/build/bin/$name" ]; then read -r hc hns < <(best "hpl/.lake/build/bin/$name")
  else echo "no hpl build of $name" >&2; exit 1; fi
  read -r rc rns < <(best "rust/target/release/$name")
  [ "$lc" = "$rc" ] && [ "$lc" = "$hc" ] || { echo "CHECKSUM MISMATCH $name: lean=$lc hpl=$hc rust=$rc" >&2; exit 1; }
  awk -v n="$name" -v N="$n" -v l="$lns" -v h="$hns" -v r="$rns" \
    'BEGIN{printf "| %s | %s | %.1f | %.1f | %.1f | %.2f | %.2f |\n", n, N, l/1e6, h/1e6, r/1e6, h/l, h/r}'
done
echo
done
