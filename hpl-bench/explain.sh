#!/usr/bin/env bash
. "$(dirname "$0")/../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/.."
. bench/hplcc.sh
lake build leaner >&2
H=$PWD/.lake/build/bin/leaner
mkdir -p bench/reports/explain
cd bench/lean
for m in BinaryTrees HashMapBench Matmul NBody Parser PersistentTree Prefix QSort Sha256 SpectralNorm Tokenizer; do
  "$H" "$m.lean" --explain > "../reports/explain/$m.txt" 2> "../reports/explain/$m.err" || { cat "../reports/explain/$m.err" >&2; echo "explain: $m failed" >&2; exit 1; }
  rm -f "../reports/explain/$m.err"
  echo "$m: $(grep -c ' var ' ../reports/explain/$m.txt) vars, $(grep -c ' site ' ../reports/explain/$m.txt) sites"
done
