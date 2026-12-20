#!/usr/bin/env bash
set -euo pipefail
ev=L1-dcache-load-misses; [ "${1:-}" = -e ] && { ev=$2; shift 2; }
[ $# -ge 1 ] || { echo "usage: $0 [-e EVENT] BINARY ARGS..." >&2; exit 2; }
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
perf record -q -e "$ev:u" -c "${PERIOD:-1009}" -o "$D/p" "$@" >/dev/null 2>"$D/err" || { cat "$D/err" >&2; echo "missprof: perf record -e $ev:u failed; run inside the nix shell of the header, or pick an event of 'perf list'" >&2; exit 2; }
perf report -i "$D/p" --stdio --no-children --sort symbol 2>/dev/null | awk -v b="$1" -v e="$ev" -v top="${TOP:-8}" '/^ +[0-9.]+%/ { k++; if (k <= top) { p = $1; $1 = $2 = ""; sub(/^ +/, ""); sub(/ +- +-$/, ""); gsub(/ /, "_"); printf "miss bin=%s event=%s rank=%d pct=%s symbol=%s\n", b, e, k, p, $0 } }'
[ -z "${ANNOTATE:-}" ] || perf annotate -i "$D/p" --stdio -s "$ANNOTATE" 2>/dev/null | awk '$1 + 0 >= 2' >&2
