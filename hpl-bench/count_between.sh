#!/usr/bin/env bash
. "$(dirname "$0")/../tests/Harness/memcap.sh"
bin=$1; n=$2; fn=$3; stop=$4
gdb -q -batch -ex "set pagination off" -ex "break $fn" -ex "run $n > /dev/null" \
  -ex "break lean_alloc_small_object_core" -ex "ignore 2 1000000000" \
  -ex "break $stop" -ex "continue" -ex "info breakpoints" "$bin" 2>&1 | grep -E "already hit" | sed -n 2p
