#!/usr/bin/env bash
set -euo pipefail
W=$HOME/.cache/nn1289; mkdir -p "$W/hpl" "$W/out"
rsync -a --exclude=.git ./ "$W/hpl/"
git rev-parse HEAD > "$W/out/COMMIT" 2> /dev/null || echo "${NN_COMMIT:-?}" > "$W/out/COMMIT"
cd "$W/hpl"
[ -z "${NN_COMMIT:-}" ] || echo "$NN_COMMIT" > "$W/out/COMMIT"
nix develop -c bash -c 'lake build leaner && bench/nn-wall.sh build '"$W/out"
