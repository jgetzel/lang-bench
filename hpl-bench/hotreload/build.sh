#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/../.."; ROOT=$PWD
. bench/hplcc.sh
lake build leaner >&2
H=$PWD/bench/hotreload; OUT=${OUT:-$PWD/.lake/hotreload}; mkdir -p "$OUT"; INC=$(lean --print-prefix)/include
t() { local s=$(date +%s%N); "$@"; echo $(( ($(date +%s%N) - s) / 1000000 )); }
leanc -O3 -rdynamic "$H/host.c" -o "$OUT/host" -ldl
HPL=$ROOT/.lake/build/bin/leaner
for v in ${@:-1 2 3}; do
  D=$OUT/v$v; mkdir -p "$D"; cp "$H/Gameplay$v.lean" "$D/Gameplay.lean"; cd "$D"; export LEAN_PATH=$D
  ms=$(t lean -o Gameplay.olean Gameplay.lean); echo "build v$v lean $ms"
  lean --run "$H/Layout.lean" Gameplay Entity > sig
  ms=$(t "$HPL" Gameplay.lean -o Gameplay.c --decl tick --decl sum --decl init 2>/dev/null); echo "build v$v hpl $ms"
  echo "const char gp_layout_sig[] = \"$(sed 's/"/\\"/g' sig)\";" > sig.c
  ms=$(t $LEAN_CC -O3 -fPIC -shared -I"$INC" -w Gameplay.c sig.c -o "$OUT/gp$v.so"); echo "build v$v cc $ms"
  cd "$H"
done
