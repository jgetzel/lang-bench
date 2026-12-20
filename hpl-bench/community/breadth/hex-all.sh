#!/usr/bin/env bash
set -euo pipefail
HPLDIR=$(cd "$(dirname "$0")/../../.." && pwd)
DIR=${1:-$HOME/.cache/breadth-pkgs}; REV=v0.10.0
LIBS="basic truncated-series arith modular primality ecpp poly poly-fast mod-arith mv-poly matrix poly-fp sparse-poly poly-z
  gfq-ring hensel roots real-roots row-reduce berlekamp conway gfq-field gf2 gfq determinant bareiss gram-schmidt lll
  berlekamp-zassenhaus perm-group graph-iso resultant number-field number-field-tower"
mkdir -p "$DIR/hex-libs"
for r in $LIBS; do
  [ -d "$DIR/hex-libs/hex-$r" ] || git clone -q --depth 1 --branch $REV "https://github.com/leanprover/hex-$r.git" "$DIR/hex-libs/hex-$r"
done
OUT=$DIR/hex-all
[ ! -e "$OUT" ] || { echo "hex-all: $OUT exists; remove it first (rm -r $OUT)" >&2; exit 2; }
mkdir -p "$OUT/Batteries/Util" "$OUT/bench"
for r in $LIBS; do
  for d in "$DIR/hex-libs/hex-$r"/Hex*/; do d=${d%/}; cp -r "$d" "$OUT/"; cp "$d.lean" "$OUT/"; done
done
cp "$DIR/batteries/Batteries/Util/Panic.lean" "$OUT/Batteries/Util/"
printf 'module\n\npublic import Batteries.Util.Panic\n' > "$OUT/Batteries.lean"
cat "$HPLDIR/lean-toolchain" > "$OUT/lean-toolchain"
for r in $LIBS; do printf '%s\t%s\t%s\n' "hex-$r" "$(git -C "$DIR/hex-libs/hex-$r" rev-parse HEAD)" "$(cat "$DIR/hex-libs/hex-$r/lean-toolchain")"; done > "$OUT/REVS.tsv"
echo "hex-all: $OUT ($(find "$OUT" -name '*.lean' | wc -l) .lean files)"
