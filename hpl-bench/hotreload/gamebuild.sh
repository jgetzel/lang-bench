#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/../.."; ROOT=$PWD
. bench/hplcc.sh
lake build leaner >&2
H=$ROOT/bench/hotreload; OUT=${OUT:-$ROOT/.lake/hotreload}; mkdir -p "$OUT/game"; INC=$(lean --print-prefix)/include
cd "$OUT/game"; cp "$H/GameLib.lean" .; export LEAN_PATH=$PWD
t() { local s=$(date +%s%N); "$@"; echo $(( ($(date +%s%N) - s) / 1000000 )); }
leanc -O3 -rdynamic "$H/gamehost.c" -o "$OUT/gamehost" -ldl
echo "build game lean-c $(t lean -c ref.c GameLib.lean)"
DECLS=""; for d in step integrate broadPhase applyDamage spawnTo buildTree walk treeSum bounce cellOf checksum spawn next unit mix initWorld stepW checkW touchW roundtripW; do DECLS="$DECLS --decl $d"; done
echo "build game hpl $(t "$ROOT/.lake/build/bin/leaner" GameLib.lean -o hpl.c $DECLS 2>/dev/null)"
echo "build game cc-lean $(t $LEAN_CC -O3 -fPIC -shared -I"$INC" -w ref.c -o "$OUT/game-lean.so")"
echo "build game cc-hpl $(t $LEAN_CC -O3 -fPIC -shared -I"$INC" -w hpl.c -o "$OUT/game-hpl.so")"
