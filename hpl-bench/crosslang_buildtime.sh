#!/usr/bin/env bash
. "$(dirname "$0")/../tests/Harness/memcap.sh"
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
LB=${LB:-$ROOT/hpl-ship/lang-bench}
SHIP=$ROOT/hpl-ship; [ -x "$SHIP/bin/leaner" ] && : "${HPL:=$SHIP/bin/leaner}" "${LEANER_LEAN_PATH:=$SHIP/lib}"
export HPL=${HPL:-$ROOT/.lake/build/bin/leaner} LEANER_LEAN_PATH=${LEANER_LEAN_PATH:-$ROOT/.lake/build/lib/lean} LB
exec nix develop "path:$LB" -c python3 -I "$ROOT/bench/crosslang_buildtime.py" "$@"
