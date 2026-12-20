#!/usr/bin/env bash
. "$(dirname "$0")/../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
R=${R:-7}
SPECS="matmul:512 nbody:5000000 spectral:1000 prefix:16777216 qsort:1000000 pipeline:1000000 zipdot:1000000"
sel=" $* "; pick() { [ "$sel" = "  " ] || [[ "$sel" == *" $1 "* ]]; }
best() { local ck="" min="" c ns; for _ in $(seq "$R"); do read -r c ns < <("$1" "$2"); [ -z "$ck" ] && ck=$c; [ "$c" = "$ck" ] || { echo "nondeterministic checksum in $1" >&2; exit 1; }; { [ -z "$min" ] || [ "$ns" -lt "$min" ]; } && min=$ns; done; echo "$ck $min"; }
ins() { perf stat -x, -e instructions:u "$1" "$2" 2>&1 >/dev/null | awk -F, '/instructions/{print $1}'; }
declare -A REF
rec() {
  for spec in $SPECS; do
    name=${spec%%:*}; n=${spec##*:}; pick "$name" || continue
    read -r ck t < <(best "$2/$name" "$n"); i=$(ins "$2/$name" "$n" || echo NA)
    [ -z "${REF[$name]:-}" ] && REF[$name]=$ck
    [ "$ck" = "${REF[$name]}" ] || { echo "m4: CHECKSUM MISMATCH $name $1 $3 $4: $ck vs ${REF[$name]}" >&2; exit 1; }
    printf 'm4 bench=%s n=%s build=%s cc=%s arch=%s ms=%s instr=%s checksum=%s\n' "$name" "$n" "$1" "$3" "$4" "$(awk -v t="$t" 'BEGIN{printf "%.1f",t/1e6}')" "$i" "$ck"
  done
}
trap '(cd hpl && lake -R env true > /dev/null 2>&1); (cd annotated && lake -R env true > /dev/null 2>&1)' EXIT
for arch in default native; do
  if [ $arch = native ]; then cf=("-Kcflags=-march=native -ffp-contract=off"); export RUSTFLAGS="-C target-cpu=native" CARGO_TARGET_DIR=$PWD/rust/target-native
  else cf=(); unset RUSTFLAGS CARGO_TARGET_DIR; fi
  (cd rust && cargo build --release) >&2
  rb=${CARGO_TARGET_DIR:-$PWD/rust/target}/release
  rec rust "$rb" - $arch
  for cc in ${CCS:-clang gcc}; do
    ( . ./hplcc.sh; hplcc_use hpl -Kcc=$cc "${cf[@]}"; hplcc_use annotated -Kcc=$cc "${cf[@]}"; hpl_fresh hpl annotated
      (cd hpl && lake build) >&2; (cd annotated && lake build) >&2
      rec hpl hpl/.lake/build/bin $cc $arch; rec annot annotated/.lake/build/bin $cc $arch )
  done
done
