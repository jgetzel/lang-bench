#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
H=$PWD/bench/hotreload/interp; O=$PWD/.lake/hotreload/interp; mkdir -p "$O"; cp "$H"/*.lean "$H/Gameplay.lean.in" "$O/"; cd "$O"; export LEAN_PATH=$PWD
lean -c State.c -o State.olean State.lean; lean -c Host.c -o Host.olean Host.lean; leanc -O1 -rdynamic Host.c State.c -o host
./host "$PWD" 20000 6 | sed 's/^/interp /'
ins() { perf stat -x, -e instructions:u -o /dev/stdout ./host "$PWD" 20000 $1 2>&1 | grep instructions | cut -d, -f1; }
a=$(ins 6); b=$(ins 26); echo "interp cost instructions_per_frame=$(( (b - a) / 20 )) n=20000"
