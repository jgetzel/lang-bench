#!/usr/bin/env bash
. "$(dirname "$0")/../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
. ../bench/hplcc.sh
N=${N:-3}; ROOT=$(cd .. && pwd); HPL=$ROOT/.lake/build/bin/leaner
( cd "$ROOT" && lake build leaner >&2 )
( cd lean && lake build >&2 ); ( cd hpl && lake build >&2 ); ( cd real/hpl && lake build >&2 )
INC=$(cd hpl && lean --print-prefix)/include
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
LEANP=$(cd hpl && lake env printenv LEAN_PATH)
best() { local b= bi=; for _ in $(seq "$N"); do
    local s e i; s=$(date +%s%N); i=$(perf stat -x, -e instructions:u -o "$T/p" "$@" >/dev/null 2>&1; awk -F, '/instructions:u/{print $1}' "$T/p"); e=$(date +%s%N)
    local ms=$(( (e - s) / 1000000 )); if [ -z "$b" ] || [ "$ms" -lt "$b" ]; then b=$ms; bi=$i; fi; done; printf '%s\t%s' "$b" "$bi"; }
for spec in real/hpl:real/lean:Json real/hpl:real/lean:Regex real/hpl:real/lean:Interp \
  hpl:lean:NBody hpl:lean:Parser hpl:lean:Sha256 hpl:lean:HashMapBench hpl:lean:Matmul hpl:lean:QSort hpl:lean:BinaryTrees \
  hpl:lean:SpectralNorm hpl:lean:PersistentTree hpl:lean:Tokenizer hpl:lean:Prefix hpl:lean:Pipeline hpl:lean:ZipDot; do
  IFS=: read -r pkg src M <<<"$spec"; S=$pkg/.lake/build/ir/hpl/$M.setup.json; F=$src/$M.lean
  [ -f "$S" ] && [ -f "$F" ] || { echo "compiletime: missing $S or $F; build the package first" >&2; exit 2; }
  export LEAN_PATH=$(cd $pkg && lake env printenv LEAN_PATH)
  printf 'lean:c\t%s\t%s\n' "$M" "$(best lean --setup "$S" "$F" -c "$T/l.c")"
  for _ in $(seq "$N"); do "$HPL" "$F" -o "$T/h.c" --setup "$S" -Z timings 2>&1 | grep '^time' || true; done |
    awk -F'\t' -v p="$M" '{ k=$2; if (!(k in m) || $3 < m[k]) m[k]=$3; if (!(k in o)) { o[k]=++c; nm[c]=k } } END { for (i=1;i<=c;i++) printf "hpl:%s\t%s\t%d\tNA\n", nm[i], p, m[nm[i]] }'
  for f in l h; do for O in -O3 -O0; do
    printf 'cc:%s%s\t%s\t%s\n' "$([ $f = l ] && echo lean || echo hpl)" "$O" "$M" "$(best "$LEAN_CC" -c -o "$T/x.o" "$T/$f.c" -I "$INC" "$O" -DNDEBUG -fPIC)"
  done; done
  printf 'size\t%s\tsrc_lines=%s lean_c=%s hpl_c=%s\n' "$M" "$(wc -l < "$F")" "$(wc -c < "$T/l.c")" "$(wc -c < "$T/h.c")"
done
