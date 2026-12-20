#!/usr/bin/env bash
# profile.sh PROGRAM [STYLE] [N]: builds <PROGRAM>/lean[-STYLE]/Main.lean with `leaner --profile`, runs it with the spec's args and
# prints the N (default 15) largest site counts (`leaner --top`: FILE:LINE top SITE KIND EVENT count=N bytes=B). The records stay in
# build/PROGRAM/profile[-STYLE].jsonl. env: HPL, LEANER_LEAN_PATH as for run.sh; run under `nix develop`.
set -eu; cd "$(dirname "$0")/.."; p=$1; s=${2:+-$2}; n=${3:-15}
HPL=${HPL:-$HOME/workspace/high-perf-lean/.lake/build/bin/leaner}; export LEAN_PATH=${LEANER_LEAN_PATH:-$(dirname "$HPL")/../lib/lean}
. "$p/spec"; o=$PWD/build/$p/profile$s; mkdir -p "build/$p"
"$HPL" "$p/lean$s/Main.lean" -o "$o.c" --profile > "$o.log" 2>&1 || { cat "$o.log"; echo "profile.sh: hpl failed on $p/lean$s/Main.lean" >&2; exit 1; }
leanc -c tools/annot_stub.c -o "$o.stub.o"
leanc -O3 -DNDEBUG -DHPL_PROFILE_WRAP -c "$o.c" -o "$o.o"
leanc "$o.o" "$o.stub.o" -Wl,--wrap=lean_alloc_small_object_core -Wl,--wrap=lean_alloc_object -o "$o"
(cd "$p" && HPL_PROFILE=$o.jsonl "$o" $args > /dev/null)
"$HPL" --top "$n" "$o.jsonl"
