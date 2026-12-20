#!/usr/bin/env bash
set -euo pipefail
[ $# -ge 1 ] || { echo "usage: $0 BINARY ARGS..." >&2; exit 2; }
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
valgrind --tool=cachegrind --cache-sim=yes --I1=32768,8,64 --D1=32768,8,64 --LL="${L2:-524288,8,64}" --cachegrind-out-file="$D/cg" "$@" > /dev/null 2> "$D/err" ||
  { tail -5 "$D/err" >&2; echo "cachesim: valgrind failed; run inside the nix shell of the header" >&2; exit 2; }
n() { sed -n "s/^==[0-9]*== $1: *\([0-9,]*\).*/\1/p" "$D/err" | tr -d ,; }
echo "sim bin=$1 instr=$(n 'I *refs') l1i_miss=$(n 'I1 *misses') l1d_miss=$(n 'D1 *misses') l2i_miss=$(n 'LLi misses') l2d_miss=$(n 'LLd misses')"
awk '/^fn=/ { f = substr($0, 4); next } /^[0-9]/ { m[f] += $7 + $10 } END { for (f in m) if (m[f] > 0) printf "%d\t%s\n", m[f], f }' "$D/cg" | sort -k1,1nr -k2 |
  awk -F'\t' -v b="$1" -v top="${TOP:-8}" 'NR <= top { gsub(/ /, "_", $2); printf "simfn bin=%s rank=%d l2d_miss=%d symbol=%s\n", b, NR, $1, $2 }'
