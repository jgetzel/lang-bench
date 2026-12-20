#!/usr/bin/env bash
. "$(dirname "$0")/../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/.."
. bench/hplcc.sh
lake build leaner >&2
H=$PWD/.lake/build/bin/leaner
mkdir -p bench/reports/par
cd bench/lean
for m in BinaryTrees HashMapBench Matmul NBody Parser PersistentTree Prefix QSort Sha256 SpectralNorm Tokenizer; do
  "$H" "$m.lean" --report 2>/dev/null | grep ' par\.' > "../reports/par/$m.txt" || true
  echo "$m: $(grep -c ' par.candidate ' ../reports/par/$m.txt) candidate, $(grep -c ' par.reject ' ../reports/par/$m.txt) reject"
done
