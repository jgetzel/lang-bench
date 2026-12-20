#!/usr/bin/env bash
set -euo pipefail
B=$(cd "$(dirname "$0")/../.." && pwd)
json=0; args=("$@"); [ "${1:-}" = "--json" ] && { json=1; shift; }
K=${1:-10000}; N=${2:-1000}
"$B/tests/run/fgame/run.sh" "${args[@]}"
[ -z "${NORUST:-}" ] || exit 0
T=$B/.lake/fgame
if [ -z "${NOBUILD:-}" ]; then
  (cd "$(dirname "$0")/rust" && cargo build --release -q >&2); cp "$(dirname "$0")/rust/target/release/fgame" "$T/rust-rust"
fi
"$T/rust-rust" "$K" "$N" > "$T/out"
ns=$(sed -n 's/^fgame time step_ns_avg=\([0-9]*\).*/\1/p' "$T/out"); ck=$(sed -n 's/^fgame checksum //p' "$T/out")
read -r p50 mx ms < <(sed -n 's/^fgame allocs p50=\([0-9]*\) max=\([0-9]*\) measured=\([0-9]*\)/\1 \2 \3/p' "$T/out")
if [ $json = 1 ]; then printf '{"bench":"fgame","variant":"rust","backend":"rust","balls":%s,"steps":%s,"allocs_p50":%s,"allocs_max":%s,"allocs_measured":%s,"cascade_max":0,"step_ns_avg":%s,"checksum":%s}\n' "$K" "$N" "$p50" "$mx" "$ms" "$ns" "$ck"
else echo "fgame variant=rust backend=rust balls=$K steps=$N allocs_p50=$p50 allocs_max=$mx allocs_measured=$ms cascade_max=0 step_ns_avg=$ns checksum=$ck"; fi
grep -v -e '^fgame time ' -e '^fgame allocs ' "$T/out" > "$T/res.rust-rust"
cmp -s "$T/res.hand-hpl" "$T/res.rust-rust" || { echo "fgame: RESULT MISMATCH between hand-hpl and rust-rust:" >&2; diff "$T/res.hand-hpl" "$T/res.rust-rust" >&2 || true; exit 1; }
