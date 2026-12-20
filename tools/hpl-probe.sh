#!/usr/bin/env bash
# tools/hpl-probe.sh: HPL and LEANER_LEAN_PATH must work together: compile game/lean-hand (imports Leaner.Annot) and
# fail loudly (exit 3) on any error or abi.mismatch record. run.sh calls it before its first hpl build (#1317: a stale hpl-ship printed
# abi.mismatch into the rows' logs and only the hpl rows said why).
cd "$(dirname "$0")/.."
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
[ -x "$HPL" ] || { echo "hpl-probe: no hpl binary at $HPL"; exit 3; }
LEAN_PATH=$LEANER_LEAN_PATH "$HPL" game/lean-hand/Main.lean -o "$d/p.c" > "$d/log" 2>&1; rc=$?
if [ $rc != 0 ] || grep -q 'abi.mismatch' "$d/log"; then
  echo "hpl-probe: FAIL: $HPL does not work with $LEANER_LEAN_PATH (exit $rc); refresh with tools/ship-hpl.sh"; grep -m3 -E 'abi.mismatch|error' "$d/log"; exit 3
fi
