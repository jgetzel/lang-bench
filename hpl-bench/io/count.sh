#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
bin=$1; a=${2:-2000}
c() { gdb -q -batch -ex "set pagination off" -ex "break lean_io_mono_nanos_now" -ex "run $1 > /dev/null" -ex "break lean_alloc_small_object_core" \
  -ex "ignore 2 1000000000" -ex "continue" -ex "info breakpoints" "$bin" 2>&1 | sed -n 's/.*already hit \([0-9]*\) time.*/\1/p' | tail -1; }
c1=$(c "$a"); c2=$(c $((2 * a)))
awk -v b="$bin" -v a="$a" -v x="$c1" -v y="$c2" 'BEGIN{printf "io-allocs bin=%s n=%d allocs=%d n2=%d allocs2=%d per_iter=%.3f\n", b, a, x, 2*a, y, (y-x)/a}'
