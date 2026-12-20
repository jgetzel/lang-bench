#!/usr/bin/env bash
. "$(dirname "$0")/../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
. ../bench/hplcc.sh
if [ "${1:-}" = --build ]; then
  hpl_fresh lean hpl
  (cd lean && lake build) >&2; (cd hpl && lake build) >&2; (cd rust && cargo build --release) >&2; ceiling/build_c.sh >&2
  shift
fi
SPECS=${*:-nbody:5000000 sha256:16777216 matmul:512 qsort:1000000 tokenizer:2000000 persistent:1000000}
CPU=${CPU:-$(taskset -pc $$ | sed 's/.*: //; s/.*[,-]//')}
for spec in $SPECS; do
  b=${spec%%:*}; n=${spec##*:}
  for be in hpl:hpl/.lake/build/bin ceil:ceiling/build rust:rust/target/release lean:lean/.lake/build/bin; do
    bin=${be#*:}/$b; [ -x "$bin" ] || continue
    out=$(perf stat -x, -e instructions:u,cycles:u taskset -c "$CPU" "$bin" "$n" 2>&1 >/dev/null) || { echo "gap: $bin failed; build it first (--build)" >&2; exit 1; }
    i=$(awk -F, '/instructions:u/{print $1}' <<<"$out"); c=$(awk -F, '/cycles:u/{print $1}' <<<"$out")
    echo "gap bench=$b backend=${be%%:*} n=$n instructions=$i cycles=$c ipc=$(awk -v i="$i" -v c="$c" 'BEGIN{printf "%.2f", i/c}')"
  done
done
