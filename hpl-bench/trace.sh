#!/usr/bin/env bash
. "$(dirname "$0")/../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/.."
. bench/hplcc.sh
lake build leaner >&2
H=$PWD/.lake/build/bin/leaner
OUT=${OUT:-$PWD/bench/profiles/hashmap.trace.jsonl}
T=$PWD/.lake/profile; mkdir -p "$T"
N=${1:-300000}
cd bench/lean
D="-Z decl-like=main.spec_4 -Z decl-like=main.spec_5"
build() {
  local name=$1; shift
  "$H" HashMapBench.lean -o "$T/$name.c" "$@" $D
  if [ $# -gt 0 ]; then
    leanc -O3 -DHPL_PROFILE_WRAP -c "$T/$name.c" -o "$T/$name.o"
    leanc "$T/$name.o" -Wl,--wrap=lean_alloc_small_object_core -Wl,--wrap=lean_alloc_object -o "$T/$name"
  else leanc -O3 "$T/$name.c" -o "$T/$name"; fi
}
build hm-plain; build hm-prof --profile; build hm-trace --trace
best() { local b=999999; for _ in 1 2 3 4 5; do local s=$(date +%s%N); "$@" > /dev/null; local e=$(( ($(date +%s%N) - s) / 1000000 )); [ $e -lt $b ] && b=$e; done; echo $b; }
export HPL_PROFILE=/dev/null HPL_TRACE=$T/hm-big.jsonl
echo "n=$N plain ms=$(best "$T/hm-plain" "$N") profile ms=$(best "$T/hm-prof" "$N") trace(min 256) ms=$(best "$T/hm-trace" "$N")"
echo "trace(min 0, ring 2^20 of the events, dump included) ms=$(HPL_TRACE_MIN=0 best "$T/hm-trace" "$N")"
HPL_TRACE=$OUT HPL_TRACE_MIN=32 "$T/hm-trace" 300 > /dev/null
"$H" trace-export "$OUT" > "${OUT%.jsonl}.chrome.json"
wc -l "$OUT" "${OUT%.jsonl}.chrome.json"
