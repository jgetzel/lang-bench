#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/../.."; . bench/hplcc.sh
lake build leaner >&2
export LEAN_PATH=$PWD/.lake/build/lib/lean${LEAN_PATH:+:$LEAN_PATH}
T=$PWD/.lake/profile; mkdir -p "$T" bench/profiles
cd bench/game
args=(); for d in $(grep -o '"--decl", "[A-Za-z]*"' hpl/lakefile.lean | sed 's/.*, "\(.*\)"/\1/'); do args+=(--decl "$d"); done
../../.lake/build/bin/leaner Game.lean -o "$T/game.c" --profile "${args[@]}"
leanc -O3 -DHPL_PROFILE_WRAP -c "$T/game.c" -o "$T/game.o"
leanc -c ../../tests/shared/annot_stub.c -o "$T/stub.o"
leanc "$T/game.o" "$T/stub.o" -Wl,--wrap=lean_alloc_small_object_core -Wl,--wrap=lean_alloc_object -o "$T/game"
HPL_PROFILE=$PWD/../profiles/game.jsonl "$T/game" ${@:-10000 600 100} > /dev/null
echo "game: $(wc -l < ../profiles/game.jsonl) lines"
