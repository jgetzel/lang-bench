#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
. ../../bench/hplcc.sh; hpl_fresh ../lean lean lean_unchecked
ROUNDS=${ROUNDS:-7}
(cd ../lean && lake build) >&2
(cd ../rust && cargo build --release) >&2
(cd lean && lake build) >&2
(cd lean_unchecked && lake build) >&2
./build_c.sh >&2
BENCHES="nbody:5000000 parser:10000000 sha256:16777216 hashmap:10000000 matmul:512"
VARIANTS="idiomatic:../lean/.lake/build/bin tuned:lean/.lake/build/bin unchecked:lean_unchecked/.lake/build/bin c:build rust:../rust/target/release"
echo "load average at start: $(cut -d' ' -f1-3 /proc/loadavg)"
echo "| benchmark | n | Lean idiomatic | Lean tuned (checked) | Lean tuned (unchecked) | M2-target C | Rust |"
echo "|---|---|---|---|---|---|---|"
for spec in $BENCHES; do
  name=${spec%%:*}; n=${spec##*:}
  declare -A min=() ck=()
  for _ in $(seq "$ROUNDS"); do
    for v in $VARIANTS; do
      vn=${v%%:*}; dir=${v#*:}
      read -r c ns < <("$dir/$name" "$n")
      [ -z "${ck[$vn]:-}" ] && ck[$vn]=$c
      [ "$c" = "${ck[$vn]}" ] || { echo "nondeterministic checksum: $vn $name" >&2; exit 1; }
      if [ -z "${min[$vn]:-}" ] || [ "$ns" -lt "${min[$vn]}" ]; then min[$vn]=$ns; fi
    done
  done
  for vn in tuned unchecked c rust; do
    [ "${ck[$vn]}" = "${ck[idiomatic]}" ] || { echo "CHECKSUM MISMATCH $name $vn: ${ck[$vn]} vs ${ck[idiomatic]}" >&2; exit 1; }
  done
  awk -v n="$name" -v N="$n" -v a="${min[idiomatic]}" -v b="${min[tuned]}" -v u="${min[unchecked]}" -v c="${min[c]}" -v r="${min[rust]}" \
    'BEGIN{printf "| %s | %s | %.0f ms (%.1fx) | %.0f ms (%.1fx) | %.0f ms (%.1fx) | %.0f ms (%.1fx) | %.0f ms |\n", n,N,a/1e6,a/r,b/1e6,b/r,u/1e6,u/r,c/1e6,c/r,r/1e6}'
  unset min ck
done
ref=$(../rust/target/release/hashmap 10000000 | cut -d' ' -f1)
for d in lean lean_unchecked; do
  best=""
  for _ in $(seq "$ROUNDS"); do
    read -r c ns < <($d/.lake/build/bin/hashmap_flat 10000000)
    [ "$c" = "$ref" ] || { echo "CHECKSUM MISMATCH hashmap_flat $d" >&2; exit 1; }
    if [ -z "$best" ] || [ "$ns" -lt "$best" ]; then best=$ns; fi
  done
  echo "extra: hashmap_flat ($d): $((best/1000000)) ms"
done
ref=$(../rust/target/release/matmul 512 | cut -d' ' -f1)
best=""
for _ in $(seq "$ROUNDS"); do
  read -r c ns < <(build/matmul_hoist 512)
  [ "$c" = "$ref" ] || { echo "CHECKSUM MISMATCH matmul_hoist" >&2; exit 1; }
  if [ -z "$best" ] || [ "$ns" -lt "$best" ]; then best=$ns; fi
done
echo "extra: matmul_hoist (C, row-level bounds checks): $((best/1000000)) ms"
echo "load average at end: $(cut -d' ' -f1-3 /proc/loadavg)"
