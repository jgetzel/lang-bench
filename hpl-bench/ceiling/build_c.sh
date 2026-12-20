#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
. "$(dirname "$0")/../../bench/hplcc.sh"
cd "$(dirname "$0")/c"
mkdir -p ../build
for f in nbody parser sha256 hashmap matmul matmul_hoist; do leanc -O3 -DNDEBUG $f.c -o ../build/$f -lm; done
