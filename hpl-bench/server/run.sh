#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
. ../../bench/hplcc.sh; hpl_fresh lean hpl
N=${N:-5}; n=${NSRV:-100000}
CPU=${CPU:-$(taskset -pc $$ | sed 's/.*: //; s/.*[,-]//')}
if [ -z "${NOBUILD:-}" ]; then
  (cd lean && lake build) >&2; (cd hpl && lake build) >&2; cargo build --release --offline --manifest-path rust/Cargo.toml >&2
fi
T=$(mktemp -d "${TMPDIR:-/tmp}/server.XXXXXX")
for be in boxed bump lean hpl; do
  case $be in boxed|bump) b=rust/target/release/$be ;; *) b=$be/.lake/build/bin/server ;; esac
  [ -x "$b" ] || { echo "server: $b missing (build failed? run without NOBUILD)" >&2; exit 1; }
  taskset -c "$CPU" "$b" "$n" > "$T/$be.out" || { echo "server: $b $n exited $?" >&2; exit 1; }
  if ! cmp -s "$T/boxed.out" "$T/$be.out"; then echo "server: OUTPUT MISMATCH boxed vs $be" >&2; diff "$T/boxed.out" "$T/$be.out" | head -5 >&2; exit 1; fi
  min=""
  for _ in $(seq "$N"); do
    s=$(date +%s%N); taskset -c "$CPU" "$b" "$n" >/dev/null; e=$(date +%s%N)
    ms=$(( (e - s) / 1000000 )); if [ -z "$min" ] || [ "$ms" -lt "$min" ]; then min=$ms; fi
  done
  ins=$(perf stat -x, -e instructions:u taskset -c "$CPU" "$b" "$n" 2>&1 >/dev/null | awk -F, '/instructions/{print $1}')
  python3 -I ../rusage.py "$T/ru" "$b" "$n" >/dev/null; rss=$(awk '{print $2}' "$T/ru")
  printf 'server\t%s\t%s\t%s\t%s\t%s\n' "$be" "$n" "$min" "${ins:-NA}" "$rss"
done
