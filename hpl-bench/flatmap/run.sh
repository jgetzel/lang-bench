#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"; ./gen.sh; B=$PWD/..
. ../../bench/hplcc.sh; hpl_fresh lean hpl $B/lean $B/hpl $B/real/lean $B/real/hpl
CPU=${CPU:-$(taskset -pc $$ | sed 's/.*: //; s/.*[,-]//')}
if [ -z "${NOBUILD:-}" ]; then
  for d in lean hpl $B/lean $B/hpl $B/real/lean $B/real/hpl; do (cd $d && lake build) >&2; done
  cargo build --release --manifest-path $B/rust/Cargo.toml >&2; cargo build --release --manifest-path $B/real/rust/Cargo.toml >&2
fi
declare -A BIN=(
  [hashmap:std:lean]=$B/lean/.lake/build/bin/hashmap [hashmap:std:hpl]=$B/hpl/.lake/build/bin/hashmap
  [hashmap:flat:lean]=lean/.lake/build/bin/hashmapflat   [hashmap:flat:hpl]=hpl/.lake/build/bin/hashmapflat
  [hashmap:rust:rust]=$B/rust/target/release/hashmap
  [csv:std:lean]=$B/real/lean/.lake/build/bin/csv        [csv:std:hpl]=$B/real/hpl/.lake/build/bin/csv
  [csv:flat:lean]=lean/.lake/build/bin/csvflat           [csv:flat:hpl]=hpl/.lake/build/bin/csvflat
  [csv:rust:rust]=$B/real/rust/target/release/csv)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
for prog in hashmap csv; do
  n=${N_hashmap:-10000000}; [ $prog = csv ] && n=${N_csv:-500000}
  ref=""
  for key in std:lean std:hpl flat:lean flat:hpl rust:rust; do
    v=${key%%:*}; be=${key##*:}; b=${BIN[$prog:$key]}
    taskset -c "$CPU" "$b" "$n" | awk '{$NF=""; print}' > "$T/out"
    [ -z "$ref" ] && { cp "$T/out" "$T/ref"; ref=1; }
    cmp -s "$T/ref" "$T/out" || { echo "OUTPUT MISMATCH $prog $key" >&2; exit 1; }
    ins=$(perf stat -x, -e instructions:u taskset -c "$CPU" "$b" "$n" 2>&1 >/dev/null | awk -F, '/instructions/{print $1}')
    printf 'flat\t%s\t%s\t%s\t%s\t%s\n' "$prog" "$v" "$be" "$n" "$ins"; echo "$prog $v $be $ins" >> "$T/rows"
  done
  g() { awk -v p=$prog -v v=$1 -v b=$2 '$1==p&&$2==v&&$3==b{print $4}' "$T/rows"; }
  for be in lean hpl; do
    printf 'ratio\t%s\t%s\tflat/std=%s\tflat/rust=%s\n' "$prog" "$be" "$(awk -v a=$(g flat $be) -v b=$(g std $be) 'BEGIN{printf "%.2f",a/b}')" \
      "$(awk -v a=$(g flat $be) -v b=$(g rust rust) 'BEGIN{printf "%.2f",a/b}')"
  done
done
