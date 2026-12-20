#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"; mkdir -p build
PATH=$HOME/.elan/toolchains/leanprover--lean4---v4.35.0/bin:$PATH
leanc -O2 -DNDEBUG share.c -o build/share_c -lpthread
rustc -O share.rs -o build/share_rs
D=${D:-20}; R=${R:-5}; THREADS=${THREADS:-"1 2 4 8 16"}
echo -e "# depth=$D nodes=$(( (1<<D)-1 )) rounds=$R loadavg_start=$(cut -d' ' -f1 /proc/loadavg) nproc=$(nproc)"
for t in $THREADS; do
  build/share_c $D $t $R | sed 's/^/c\t/'
  build/share_rs $D $t $R | sed 's/^/rust\t/'
done
echo -e "# loadavg_end=$(cut -d' ' -f1 /proc/loadavg)"
