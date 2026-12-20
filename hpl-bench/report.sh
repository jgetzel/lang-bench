#!/usr/bin/env bash
. "$(dirname "$0")/../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/.."
. bench/hplcc.sh
lake build leaner >&2
H=$PWD/.lake/build/bin/leaner
mkdir -p bench/reports
cd bench/lean
r() { m=$1; shift; "$H" "$m.lean" --report "$@" > "../reports/$m.txt"; echo "$m: $(grep -c ' site ' ../reports/$m.txt) sites"; }
r NBody --decl advance --decl energy --decl offsetMomentum
r Parser --decl gen --decl parse
r Sha256 --decl sha256 --decl compress --decl rotr
r Matmul --decl matmul --decl fill
r HashMapBench -Z decl-like=main.spec_4 -Z decl-like=main.spec_5
