#!/usr/bin/env bash
cd "$(dirname "$0")/.."
err=$(mktemp)
( ulimit -v $((4 * 1024 * 1024)); timeout 120 gcc -I"$(lean --print-prefix)/include" -O2 -c research/gcc-musttail/reduced.c -o /dev/null ) 2>"$err"
ec=$?
grep -q 'internal compiler error' "$err" && ice=yes || ice=no
rm -f "$err"
echo "gcc-musttail gcc=$(gcc -dumpfullversion) ice=$ice exit=$ec"
