#!/usr/bin/env bash
. "$(dirname "$0")/../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/annotated"
. ../../bench/hplcc.sh; hpl_fresh .
lake build >&2
T=$(dirname "$(dirname "$(elan which lean)")")
SYS=$(echo | cc -E -v -x c - 2>&1 | sed -n '/^#include <...>/,/^End/p' | grep '^ /.*glibc' | sed 's/^ /-isystem /' | tr '\n' ' ')
for k in ${@:-Matmul NBody SpectralNorm Prefix QSort Pipeline ZipDot}; do
  C=.lake/build/ir/hpl/$k.c
  "$T/bin/clang" -O3 -DNDEBUG -ffp-contract=off -fPIC -I"$T/include" -isystem "$T/include/clang" $SYS -c -o /dev/null \
    $C -Rpass=loop-vectorize -Rpass=slp-vectorizer -Rpass-missed=loop-vectorize -Rpass-missed=slp-vectorizer \
    -Rpass-analysis=loop-vectorize 2>&1 | awk -v k="$k" -v C="$C" '
      BEGIN { while ((getline l < C) > 0) { n++; if (l ~ /^[A-Za-z_].*\) *\{$/) { match(l, /lp_[A-Za-z0-9_]*|[A-Za-z0-9_]+\(/); cur = substr(l, RSTART, RLENGTH); sub(/\($/, "", cur) } fn[n] = cur } }
      /remark:/ { loc=$1; sub(/: remark:.*/, "", loc); t=$0; sub(/^[^ ]* remark: /, "", t); sub(/ \[-Rpass[^]]*\]$/, "", t)
        split(loc, a, ":"); f = (a[1] == C) ? fn[a[2]] : "-"; sub(/^.*\/lean\//, "", loc)
        kind = (t ~ /^vectorized loop|^SLP vectorized|^Vectorized/) ? "passed" : (t ~ /^loop not vectorized: /) ? "analysis" : "missed"
        print "remark kernel=" k, loc, "fn=" f, "kind=" kind, t }' | sort -u
done
