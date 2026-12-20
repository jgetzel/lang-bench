#!/usr/bin/env bash
. "$(dirname "$0")/../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/.."
. bench/hplcc.sh
lake build leaner >&2
H=$PWD/.lake/build/bin/leaner
OUT=$PWD/bench/profiles; mkdir -p "$OUT"
T=$PWD/.lake/profile; mkdir -p "$T"
cd bench/lean
run() {
  local name=$1 mod=$2 n=$3; shift 3
  [ $# -gt 0 ] || return 0
  "$H" "$mod.lean" -o "$T/$name.c" --profile "$@"
  leanc -O3 -DHPL_PROFILE_WRAP -c "$T/$name.c" -o "$T/$name.o"
  leanc "$T/$name.o" -Wl,--wrap=lean_alloc_small_object_core -Wl,--wrap=lean_alloc_object -o "$T/$name"
  HPL_PROFILE="$OUT/$name.jsonl" "$T/$name" "$n" > /dev/null
  echo "$name: $(wc -l < "$OUT/$name.jsonl") lines"
}
sel() { [ -z "${ONLY:-}" ] || [[ " $ONLY " == *" $1 "* ]]; }
sel nbody && run nbody NBody 1000 --decl advance --decl energy --decl offsetMomentum
sel parser && run parser Parser 1000 --decl gen --decl parse
sel sha256 && run sha256 Sha256 4096 --decl sha256 --decl compress --decl rotr
sel matmul && run matmul Matmul 64 --decl matmul --decl fill
sel hashmap && run hashmap HashMapBench 1000 -Z decl-like=main.spec_4 -Z decl-like=main.spec_5
sel pipeline && run pipeline Pipeline 1000 --decl kernel --decl gen
sel pipeline && run pipeline-nofuse Pipeline 1000 --decl kernel --decl gen -Z disable=fuse
sel zipdot && run zipdot ZipDot 1000 --decl kernel --decl gen
sel zipdot && run zipdot-nofuse ZipDot 1000 --decl kernel --decl gen -Z disable=fuse
true
