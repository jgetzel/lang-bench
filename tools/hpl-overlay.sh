#!/usr/bin/env bash
set -euo pipefail
LB=$(cd "$(dirname "$0")/.." && pwd); D=$(cd "${1:?usage: hpl-overlay.sh <hpl checkout>}" && pwd)
mkdir -p "$D/bench"
rsync -a --exclude=history.tsv --exclude=gate.allow "$LB/hpl-bench/" "$D/bench/"
ln -sfn "$LB/hpl-bench/history.tsv" "$D/bench/history.tsv"
ln -sfn "$LB/hpl-bench/gate.allow" "$D/bench/gate.allow"
link() { mkdir -p "$D/bench/$(dirname "$1")"; ln -sfn "$D/$2" "$D/bench/$1"; }
link fgame/Hand.lean tests/run/fgame/Hand.lean
link fgame/Natural.lean tests/run/fgame/Natural.lean
link game/cascade.c tests/Harness/game/cascade.c
link runtime-wall/annot_stub.c tests/run/runtime-wall/annot_stub.c
link runtime-wall/game2-pairs/Main.lean tests/run/runtime-wall/game2-pairs/Main.lean
link parallel/hpl/ParHpl.lean tests/run/parallel/hpl/ParHpl.lean
