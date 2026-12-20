#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD
W=${W:?}
HPL=${HPL:?}
HPL_ROOT=$(cd "$(dirname "$HPL")/../../.." && pwd)
LEANER_LEAN_PATH=$HPL_ROOT/.lake/build/lib/lean
case ${1:-} in
one)
  shift; p=$1 b=$2 src=$3 mode=$4
  d=$W/$p/$b-$mode; mkdir -p "$d"
  export PATH=$G/bin:$PATH LEAN_CC=$G/bin/leaner-cc
  opts=(); [ "$mode" != typed ] || opts=(-Z typed)
  { LEAN_PATH=$LEANER_LEAN_PATH "$HPL" "$ROOT/$src/Main.lean" -o "$d/main.c" --runtime leaner "${opts[@]}" &&
    leanc -O3 -DNDEBUG -c "$d/main.c" -o "$d/main.o" &&
    { leanc "$d/main.o" -o "$d/main" || { leanc -c tools/annot_stub.c -o "$d/stub.o" && leanc "$d/main.o" "$d/stub.o" -o "$d/main"; }; }; } > "$d/log" 2>&1 || { rm -f "$d/main"; echo "build FAIL $p $b $mode"; }
  exit 0 ;;
rust)
  shift; p=$1
  mkdir -p "$W/$p"
  rustc --edition 2021 -C opt-level=3 "$ROOT/$p/rust/main.rs" -o "$W/$p/rust" > "$W/$p/rust.log" 2>&1 || { rm -f "$W/$p/rust"; echo "build FAIL $p rust"; }
  exit 0 ;;
esac
G=$(cd "$HPL_ROOT" && lake query leanercc) || exit 1
export G
[ -x "$G/bin/leaner-cc" ] && grep -qx "build=release" "$G/config.sh" && grep -qx "lto=thin" "$G/config.sh" && grep -qx "cc=clang" "$G/config.sh" || { echo "walltime-build: $G is not the release thin-LTO clang toolchain"; exit 1; }
echo "toolchain $G"
mkdir -p "$W"; : > "$W/rows"
for s in */spec; do
  p=${s%/spec}
  [ -d "$p/rust" ] || continue
  [ -z "${PROGS:-}" ] || [[ " $PROGS " == *" $p "* ]] || continue
  hs=$p/lean; [ ! -d "$p/hpl" ] || hs=$p/hpl
  [ -d "$hs" ] || continue
  echo "$p hpl $hs" >> "$W/rows"
  for v in "$p"/lean-*/; do
    [ -d "$v" ] || continue
    v=${v%/}; echo "$p hpl-${v##*/lean-} $v" >> "$W/rows"
  done
done
J=${J:-12}
while read -r p b src; do for m in plain typed; do echo "one $p $b $src $m"; done; done < "$W/rows" | xargs -P "$J" -L1 bash "$0"
cut -d' ' -f1 "$W/rows" | sort -u | xargs -P "$J" -I{} bash "$0" rust {}
