#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/../.."; ROOT=$PWD; . bench/hplcc.sh
K=${K:-1000}; N=${N:-200}; T=$ROOT/.lake/fgame
name=$(IFS=,; echo "$*"); D=$ROOT/.lake/fgame-ablate/${name:-none}; mkdir -p "$D"
python3 -I - "$ROOT/bench/fgame" "$D" "$@" <<'PY'
import sys, os
src, out, names = sys.argv[1], sys.argv[2], sys.argv[3:]
exec(open(os.path.join(src, 'ablate_patches.py')).read())
if names == ['--list']:
    for n, (what, _) in P.items(): print(f'fgame patch {n}: {what}')
    sys.exit(3)
for n in names:
    if n not in P: sys.exit(f'ablate: no patch "{n}"; bench/fgame/ablate.sh --list prints them')
if 'statem' in names: names = [n for n in names if n != 'systems']  # statem includes it
s = open(os.path.join(src, 'Natural.lean')).read()
for n in sorted(names, key=lambda n: n != 'loop'):  # loop first: statem also edits the text loop replaces
    for a, b in P[n][1]:
        if a not in s:
            if n == 'statem' and 'loop' in names: continue
            sys.exit(f'ablate: the text patch "{n}" replaces is not in Natural.lean (changed by another patch of this run, or Natural.lean was edited: update bench/fgame/ablate_patches.py): {a[:70]!r}')
        s = s.replace(a, b)
s = s.replace('FRAMECALL', 'frame w' if 'statem' in names else '(frame.run w).2')
open(os.path.join(out, 'Natural.lean'), 'w').write(s)
PY
[ "${1:-}" != --list ] || exit 0
[ -x "$T/hand-hpl" ] && [ -f "$T/count.o" ] || { echo "ablate: run bench/fgame/run.sh first (it builds .lake/fgame)" >&2; exit 2; }
{ lake -q build hpl >/dev/null 2>&1 || lake build leaner >&2; }
export LEAN_PATH=$ROOT/.lake/build/lib/lean${LEAN_PATH:+:$LEAN_PATH}
cp lean-toolchain "$D/"
(cd "$D" && "$ROOT"/.lake/build/bin/leaner Natural.lean -o n.c --strict -Z allow-boxed ${HPLFLAGS:-} 2>n.log) \
  || { grep -v ': note:' "$D/n.log" >&2; echo "ablate: hpl refused $D/Natural.lean" >&2; exit 1; }
leanc -O3 -DNDEBUG -c "$D/n.c" -o "$D/n.o"
leanc "$D/n.o" "$T/stub.o" -o "$D/n"
leanc "$D/n.o" "$T/stub.o" "$T/count.o" -Wl,--wrap=lean_dec_ref_cold -Wl,--wrap=mi_free -Wl,--wrap=lean_alloc_object -Wl,--wrap=lean_alloc_small_object_core -Wl,--wrap=lean_io_mono_nanos_now -o "$D/n-count"
p50() { "$D/n-count" "$1" "$N" 2>&1 >"$D/out" | sed -n 's/^game frame f=\([0-9]*\) .* allocs=\([0-9]*\) .*/\1 \2/p' | awk -v n="$N" '$1 >= int(n / 10) { a[++m] = $2 } END { asort(a); print a[int((m + 1) / 2)] + 0 }'; }
b=$(p50 $((2 * K))); a=$(p50 "$K")
res=equal; "$T/hand-hpl" "$K" "$N" | grep -v '^fgame time ' | cmp -s - <(grep -v '^fgame time ' "$D/out") || res=DIFFERENT
ins() { perf stat -x, -e instructions:u "$D/n" "$K" "$1" 2>&1 >/dev/null | awk -F, '/instructions:u/{print $1}'; }
i=NA; if command -v perf >/dev/null && i1=$(ins "$N") && i3=$(ins $((3 * N))) && [[ "$i1" =~ ^[0-9]+$ && "$i3" =~ ^[0-9]+$ ]]; then i=$(( (i3 - i1) / (2 * N) )); fi
echo "fgame ablate patches=${name:-none} balls=$K steps=$N allocs_p50=$a allocs_p50_2k=$b per_ball=$(( (b - a) / K )) lean_layout_notes=$(grep -c "keeps its arrays in Lean's layout" "$D/n.log" || true) instr_per_step=$i result=$res"
