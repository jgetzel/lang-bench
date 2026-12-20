#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/../.."; ROOT=$PWD; . bench/hplcc.sh
v=${1:-natural}; K=${2:-1000}; N=${3:-200}
case $v in hand) src=Hand.lean;; natural) src=Natural.lean;; *) echo "usage: $0 [hand|natural] [K STEPS]" >&2; exit 2;; esac
src=${SRC:-$ROOT/bench/fgame/$src}
{ lake -q build hpl >/dev/null 2>&1 || lake build leaner >&2; }
export LEAN_PATH=$ROOT/.lake/build/lib/lean${LEAN_PATH:+:$LEAN_PATH}
T=$ROOT/.lake/fgame-profile; mkdir -p "$T" bench/profiles
out=$ROOT/bench/profiles/fgame-$v.jsonl; [ -z "${SRC:-}" ] || out=$T/profile.jsonl
(cd "$(dirname "$src")" && "$ROOT"/.lake/build/bin/leaner "$(basename "$src")" -o "$T/p.c" --strict --profile ${HPLFLAGS:-} 2>"$T/hpl.log") \
  || { grep -v ': note:' "$T/hpl.log" >&2; echo "fgame: leaner --profile refused $src" >&2; exit 1; }
leanc -c tests/shared/annot_stub.c -o "$T/stub.o"
leanc -O3 -DNDEBUG -DHPL_PROFILE_WRAP -c "$T/p.c" -o "$T/p.o"
leanc "$T/p.o" "$T/stub.o" -Wl,--wrap=lean_alloc_small_object_core -Wl,--wrap=lean_alloc_object -o "$T/p"
HPL_PROFILE=$out "$T/p" "$K" "$N" > /dev/null
python3 -I - "$out" "$v" "$K" "$N" "${MIN:-0.5}" <<'PY'
import json, sys
rows = [json.loads(l) for l in open(sys.argv[1]) if l.strip()]
rows = [r for r in rows if r.get("record") == "profile" and r["event"] in ("alloc", "share-copy", "grow")]
n = int(sys.argv[4])
for r in sorted([r for r in rows if r["count"] / n >= float(sys.argv[5])], key=lambda r: (-r["count"], r["site"], r["event"])):
    print(f'fgame profile variant={sys.argv[2]} balls={sys.argv[3]} steps={n} site={r["site"]} kind={r["kind"]} event={r["event"]} per_step={r["count"] / n:.2f} bytes_per_step={r.get("bytes", 0) / n:.0f} pos={r.get("pos", "-")}')
PY
