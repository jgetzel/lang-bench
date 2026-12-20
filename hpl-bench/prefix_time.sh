#!/usr/bin/env bash
. "$(dirname "$0")/../tests/Harness/memcap.sh"
cd "$(dirname "$0")"; . ../bench/hplcc.sh; hpl_fresh lean hpl
(cd lean && lake build prefix) >&2; (cd hpl && lake build prefix) >&2; (cd rust && cargo build --release) >&2
for b in lean/.lake/build/bin/prefix hpl/.lake/build/bin/prefix rust/target/release/prefix; do
  [ -x $b ] || continue
  for i in 1 2 3 4 5; do $b 16777216; done | awk -v b=$b '{printf "%s ", $2/1e6} END{print " ms " b}'
done
