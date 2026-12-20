#!/usr/bin/env bash
. "$(dirname "$0")/../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/real"
. ../../bench/hplcc.sh
N=${N:-3}; CONFIGS=${CONFIGS:-"lean hpl hpl+split4 hpl+dev hpl+dev+split4"}; PHASES=${PHASES:-1}
ROOT=$(cd ../.. && pwd); HPL=$ROOT/.lake/build/bin/leaner
TIMEFORMAT='%R %U %S'
trap 'git -C "$ROOT" checkout -- bench/real/lean/Json.lean bench/real/lean/Regex.lean bench/real/lean/Interp.lean' EXIT
( cd "$ROOT" && lake build leaner >&2 )

export LAKE_ARTIFACT_CACHE=false
K=0
edit() {
  K=$((K + 1))
  case $1 in
    json)   sed -i -E "s/(s\{n % )[0-9]+/\1$((1000 + K))/" lean/Json.lean ;;
    regex)  sed -i -E "s/(x \* 6364136223846793005 \+ )[0-9]+/\11442695040888963$((100 + K))/" lean/Regex.lean ;;
    interp) sed -i -E "s/(m\.steps \+ )[0-9]+/\1$((1 + K))/" lean/Interp.lean ;;
  esac
}

ms() { awk -v t="$1" 'BEGIN{printf "%d", t*1000}'; }
timed() {
  local t; t=$( { time "$@" >/dev/null 2>&1; } 2>&1 ) || { echo "buildtime: failed: $*" >&2; exit 1; }
  set -- $t; echo "$(ms "$1") $(ms "$2") $(ms "$3")"
}
minrow() { sort -n | head -1; }

if [ "$PHASES" = 1 ]; then
  ( cd hpl && lake build >/dev/null 2>&1 )
  export LEAN_PATH=$(cd hpl && lake env printenv LEAN_PATH)
  INC=$(cd hpl && lean --print-prefix)/include
  T=$(mktemp -d)
  for spec in json:Json regex:Regex interp:Interp; do
    IFS=: read -r p M <<<"$spec"; S=hpl/.lake/build/ir/$M.setup.json
    best() { local b=; for _ in $(seq "$N"); do local v; v=$("$@"); if [ -z "$b" ] || [ "$v" -lt "$b" ]; then b=$v; fi; done; echo "$b"; }
    wall() { local s e; s=$(date +%s%N); "$@" >/dev/null 2>&1; e=$(date +%s%N); echo $(( (e - s) / 1000000 )); }
    printf 'phase\t%s\tlean-frontend\t%s\n' "$p" "$(best wall lean --setup "$S" lean/$M.lean -c "$T/l.c")"
    lean --setup "$S" lean/$M.lean -c "$T/l.c" -Dprofiler=true -Dprofiler.threshold=1000000 2>&1 | awk -v p="$p" '
      /^\t/ { n=$0; sub(/^\t/,"",n); v=n; sub(/.* /,"",v); sub(/ [0-9.]+m?s$/,"",n); x=v; sub(/[a-z]+$/,"",x); if (v ~ /ms$/) x=x+0; else x=x*1000;
              gsub(/ /,"-",n); printf "phase\t%s\tlean-profiler:%s\t%d\n", p, n, x }'
    for _ in $(seq "$N"); do "$HPL" lean/$M.lean -o "$T/h.c" --setup "$S" -Z timings 2>&1 | grep '^time' || true; done |
      awk -F'\t' -v p="$p" '{ k=$2; if (!(k in m) || $3 < m[k]) m[k]=$3; if (!(k in o)) { o[k]=++c; names[c]=k } } END { for (i=1;i<=c;i++) printf "phase\t%s\thpl:%s\t%d\n", p, names[i], m[names[i]] }'
    for f in l h; do for O in -O0 -O3; do
      printf 'phase\t%s\tcc:%s%s\t%s\n' "$p" "$([ $f = l ] && echo lean-c || echo hpl-c)" "$O" "$(best wall "$LEAN_CC" -c -o "$T/x.o" "$T/$f.c" -I "$INC" "$O" -DNDEBUG -fPIC $hplcc_rel_cflags)"
    done; done
    printf 'phase\t%s\tc-bytes\t%s\n' "$p" "lean-c=$(wc -c < "$T/l.c") hpl-c=$(wc -c < "$T/h.c")"
  done
  rm -rf "$T"
fi

for cfg in $CONFIGS; do
  case $cfg in
    lean) dir=lean; k=() ;;
    hpl) dir=hpl; k=() ;;
    hpl+split4) dir=hpl; k=(-Ksplit=4) ;;
    hpl+dev) dir=hpl; k=(-Kbuild=dev) ;;
    hpl+dev+split4) dir=hpl; k=(-Kbuild=dev -Ksplit=4) ;;
    *) echo "buildtime: unknown config $cfg" >&2; exit 2 ;;
  esac
  if [ $dir = lean ] && [ "$cfg" != lean ]; then continue; fi
  (cd $dir && lake -R "${k[@]}" env true > /dev/null)
  build() { ( cd $dir && lake build ) ; }
  rows=$(for _ in $(seq "$N"); do rm -rf $dir/.lake/build; mkdir -p $dir/.lake; hplcc_stamp > $dir/.lake/cc-stamp; timed build; done | minrow)
  set -- $rows; printf 'build\t%s\tclean\t%s\t%s\t%s\n' "$cfg" "$1" "$2" "$3"
  for p in json regex interp; do
    rows=$(for _ in $(seq "$N"); do edit "$p"; timed build; done | minrow)
    set -- $rows; printf 'build\t%s\tedit:%s\t%s\t%s\t%s\n' "$cfg" "$p" "$1" "$2" "$3"
  done
done
[ "${BUILDPROFILES:-0}" = 0 ] || "$ROOT/bench/buildprofiles.sh"
