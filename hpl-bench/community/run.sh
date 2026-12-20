#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
. ../../bench/hplcc.sh; hpl_fresh lean hpl
(cd lean && lake build) >&2; (cd hpl && lake build) >&2; cargo build --release --manifest-path rust/Cargo.toml >&2
N=${N:-3}; o=out; mkdir -p $o reports; rm -f $o/*.cg
SPECS="json:cjson:json:8000:1500 bat:batdata:bat:200000:40000 csv:parsercsv:pcsv:20000:4000"
printf 'result\tprog\tbackend\tn\tinstructions\tms\n'
for spec in $SPECS; do
  IFS=: read -r prog exe rbin n cn <<<"$spec"
  for be in lean hpl rust; do
    case $be in lean|hpl) bin=$be/.lake/build/bin/$exe;; rust) bin=rust/target/release/$rbin;; esac
    $bin $n > $o/$prog.$be.out 2>/dev/null
    min=""; for _ in $(seq "$N"); do s=$(date +%s%N); $bin $n >/dev/null 2>&1; e=$(date +%s%N); ms=$(( (e - s) / 1000000 )); { [ -z "$min" ] || [ "$ms" -lt "$min" ]; } && min=$ms; done
    ins=$(perf stat -x, -e instructions:u $bin $n 2>&1 >/dev/null | awk -F, '/instructions/{print $1}')
    printf 'result\t%s\t%s\t%s\t%s\t%s\n' "$prog" "$be" "$n" "${ins:-NA}" "$min"
    ins0=$(perf stat -x, -e instructions:u $bin 0 2>&1 >/dev/null | awk -F, '/instructions/{print $1}') || true
    printf 'startup\t%s\t%s\t%s\n' "$prog" "$be" "${ins0:-NA}"
    valgrind --tool=callgrind --callgrind-out-file=$o/$prog.$be.cg $bin $cn >/dev/null 2>$o/$prog.$be.vg
  done
  cmp -s $o/$prog.lean.out $o/$prog.hpl.out && cmp -s $o/$prog.lean.out $o/$prog.rust.out && echo "# $prog: outputs equal (lean, hpl, rust)" || { echo "# $prog: OUTPUTS DIFFER"; exit 1; }
done
rm -rf $o/c-lean $o/c-hpl; mkdir -p $o/c-lean $o/c-hpl; cp lean/.lake/build/ir/*.c $o/c-lean/; cp -r lean/.lake/build/ir/*/ $o/c-lean/ 2>/dev/null || true
cp hpl/.lake/build/ir/hpl/*.c $o/c-hpl/
python3 owner.py $o > $o/owner.tsv; cat $o/owner.tsv
