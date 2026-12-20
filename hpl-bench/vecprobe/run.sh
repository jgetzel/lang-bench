#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
ROUNDS=${ROUNDS:-7}
T=$(cd ../ceiling/lean && lake env printenv LEAN_SYSROOT 2>/dev/null || true); [ -d "${T:-/nonexistent}/bin" ] || T=$(dirname "$(dirname "$(cd ../ceiling/lean && lake env which lean)")")
CLANG=$T/bin/clang
SYS=$(echo | cc -E -v -x c - 2>&1 | sed -n '/^#include <...>/,/^End/p' | grep '^ /.*glibc' | sed 's/^ /-isystem /' | tr '\n' ' ')
FLAGS="-O3 -DNDEBUG -I$T/include -ffp-contract=off -fstack-clash-protection -fdata-sections -ffunction-sections -fPIC -fvisibility=hidden -isystem $T/include/clang $SYS"
REMARKS="-Rpass=loop-vectorize|slp-vectorizer -Rpass-missed=loop-vectorize|slp-vectorizer -Rpass-analysis=loop-vectorize"
(cd ../rust && cargo build --release) >&2
mkdir -p out/remarks out/bin
declare -A SIZE=([matmul]=512 [nbody]=5000000 [prefix]=16777216 [spectral]=1000)
KERNELS=${KERNELS:-"matmul nbody prefix spectral"}
declare -A VAR=([base]="" [restrict]="-DV_RESTRICT" [norc]="-DV_NORC" [nobc]="-DV_NOBC" [all3]="-DV_RESTRICT -DV_NORC -DV_NOBC"
  [nobc+norc]="-DV_NORC -DV_NOBC" [soa]="-DV_SOA" [soa+all3]="-DV_SOA -DV_RESTRICT -DV_NORC -DV_NOBC"
  [cache]="-DV_NORC -DV_CACHE" [cache+restrict]="-DV_NORC -DV_CACHE -DV_RESTRICT" [hoist]="-DV_HOIST" [hoist+restrict]="-DV_HOIST -DV_RESTRICT")
ORDER="base restrict norc nobc nobc+norc all3 soa soa+all3 cache cache+restrict hoist hoist+restrict"
IDS=""
for k in $KERNELS; do
  for v in $ORDER; do
    case $v in soa*) [ $k = nbody ] || continue;; hoist*|cache*) [ $k = matmul ] || continue;; esac
    for arch in default native fast; do
      [ $arch = fast ] && case $v in base|all3|soa+all3|hoist+restrict) ;; *) continue;; esac
      flags=${VAR[$v]}; [ $arch = native ] && flags="$flags -march=native"; [ $arch = fast ] && flags="$flags -ffast-math"
      id=$k.$v.$arch
      $CLANG $FLAGS $flags $REMARKS -c $k.c -o out/bin/$id.o 2> out/remarks/$id.txt
      $T/bin/leanc out/bin/$id.o -o out/bin/$id -lm
      IDS="$IDS $id"
    done
  done
done
: > out/results.tsv
for k in $KERNELS; do
  declare -A best=() ck=()
  for _ in $(seq "$ROUNDS"); do
    for id in rust $(for i in $IDS; do case $i in $k.*) echo $i;; esac; done); do
      exe=out/bin/$id; [ $id = rust ] && exe=../rust/target/release/$k
      read -r c ns < <($exe ${SIZE[$k]})
      ck[$id]=$c; if [ -z "${best[$id]:-}" ] || [ "$ns" -lt "${best[$id]}" ]; then best[$id]=$ns; fi
    done
  done
  hot=$(grep -n 'HOT' $k.c | cut -d: -f1 | tr '\n' ' ')
  for id in $(for i in $IDS; do case $i in $k.*) echo $i;; esac; done); do
    rem=""
    for l in $hot; do
      r=$(grep -E "^$k\.c:($l|$((l+1))):[0-9]+: remark" out/remarks/$id.txt | sed -E "s/^$k\.c:[0-9]+:[0-9]+: remark: //; s/ \[-R[^]]*\]//" | sort -u | tr '\n' '|' || true)
      rem="$rem[L$l] $r"
    done
    IFS=. read -r _ v arch <<<"$id"
    same=same; [ "${ck[$id]}" = "${ck[rust]}" ] || same=DIFFERENT
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' $k $v $arch $((${best[$id]}/1000)) $same $((${best[rust]}/1000)) "${ck[$id]}" "$rem" >> out/results.tsv
  done
  unset best ck
done
echo done
