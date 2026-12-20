#!/usr/bin/env bash
set -euo pipefail
LB=$(cd "$(dirname "$0")/.." && pwd)
[ $# -ge 2 ] || { echo "usage: hpl-at.sh <hpl checkout dir | hpl commit> <script under hpl-bench, e.g. gate.sh or real/run3.sh> [args]" >&2; exit 2; }
D=$1; script=$2; shift 2
if [ ! -d "$D" ]; then
  R=${HPL_REPO:-$HOME/workspace/high-perf-lean}
  c=$(git -C "$R" rev-parse --short=10 "$D^{commit}")
  D=$LB/.work/hpl-$c
  [ -e "$D/.git" ] || { mkdir -p "$LB/.work"; git -C "$R" worktree add -q --detach "$D" "$c"; }
fi
D=$(cd "$D" && pwd)
(cd "$D" && lake build leaner >&2)
"$LB/tools/hpl-overlay.sh" "$D"
exec "$D/bench/$script" "$@"
