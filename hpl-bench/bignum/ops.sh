#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
. bench/hplcc.sh
D=${1:-.lake/bnops}; mkdir -p "$D"
MODES=${MODES:-lean runtime bnlean}
SIZES=${SIZES:-2 8 64 1000 4000}
OPS=${OPS:-add mul div}
for m in $MODES; do
  case $m in
    lean) lean -c "$D/$m.c" bench/bignum/BnOps.lean ;;
    runtime) .lake/build/bin/leaner bench/bignum/BnOps.lean -o "$D/$m.c" 2> "$D/$m.err" ;;
    bnlean) .lake/build/bin/leaner bench/bignum/BnOps.lean -o "$D/$m.c" -Z bignum=lean 2> "$D/$m.err" ;;
    bngmp) .lake/build/bin/leaner bench/bignum/BnOps.lean -o "$D/$m.c" -Z bignum=gmp 2> "$D/$m.err" ;;
  esac
  leanc -O3 -c "$D/$m.c" -o "$D/$m.o" && leanc "$D/$m.o" -o "$D/$m"
done
icount() { perf stat -x, -e instructions:u -o "$D/perf" "$@" > "$D/out"; grep instructions "$D/perf" | cut -d, -f1; }
for k in $SIZES; do
  for op in $OPS; do
    case $op in add|sub) n=$(( 40000000 / k )) ;; *) n=$(( 20000000 / (k * k) + 20 )) ;; esac
    ref=""
    for m in $MODES; do
      t=$(icount "$D/$m" "$op" "$k" "$n"); o=$(cat "$D/out")
      b=$(icount "$D/$m" none "$k" "$n")
      [ -z "$ref" ] && ref=$o
      [ "$o" = "$ref" ] || { echo "bnops: $op $k: $m printed $o, ${MODES%% *} $ref" >&2; exit 1; }
      printf 'bnops\t%s\t%s\t%s\tmode=%s\tinstr_per_op=%s\n' "$op" "$k" "$n" "$m" "$(awk -v t="$t" -v b="$b" -v n="$n" 'BEGIN{printf "%.1f", (t-b)/n}')"
    done
  done
done
