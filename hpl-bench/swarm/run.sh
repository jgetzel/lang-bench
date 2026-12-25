#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
. "$(dirname "$0")/../../bench/hplcc.sh"
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
HERE=$ROOT/bench/swarm
PIN=$(cat "$HERE/PIN")
SKILLS=${SKILLS_REPO:-$HOME/.cache/lang-bench/jgetzel-skills}
[ -e "$SKILLS/.git" ] || git clone -q https://github.com/jgetzel/jgetzel-skills "$SKILLS" >&2
git -C "$SKILLS" cat-file -e "$PIN^{commit}" 2>/dev/null || git -C "$SKILLS" fetch -q origin "$PIN" >&2
SW=${SWARM_SKILLS_DIR:-$HOME/.cache/lang-bench/swarm-skills}/$(printf %s "$ROOT" | sha1sum | cut -c1-10); mkdir -p "$SW"
S=$SW/$PIN
if [ ! -e "$S/.done" ]; then
  rm -rf "$S"; mkdir -p "$S"
  git -C "$SKILLS" archive "$PIN" | tar -x -C "$S"
  touch "$S/.done"
fi
[ -e "$S/.sqlite" ] || nix build -o "$S/.sqlite" "git+file://$SKILLS?rev=$PIN&allRefs=1#sqlite" >&2
export SWARM_SQLITE=$S/.sqlite
ln -sfn "$S" "$HERE/src"
[ -e "$S/claim/.lake/build" ] || (cd "$S/claim" && ./build.sh) >&2
cd "$S/swarm/lean"
lake build swarm-lean >&2
L=$(mktemp); (cd "$HERE/hpl" && lake build swarm-lean) 2>&1 | tee "$L" >&2
p=$(grep -c '^PANIC' "$L" || true); rm -f "$L"
[ "$p" = 0 ] || { echo "FAIL: $p PANIC lines in the hpl build of swarm-lean" >&2; exit 1; }
lake -d "$ROOT" exe hpltest --borrow-entry "$HERE"/hpl/.lake/build/ir/hpl/*.hpli || { echo "FAIL: an exported entry makes a borrowed parameter exclusive (above)" >&2; exit 1; }
N=${N:-300}; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
for be in lean hpl; do
  case $be in lean) bin=.lake/build/bin/swarm-lean;; hpl) bin=$HERE/hpl/.lake/build/bin/swarm-lean;; esac
  export SWARM_DB=$T/$be.db SWARM_LEAN_STRICT=1
  env -u SWARM -u SWARM_NAME $bin new bench > /dev/null
  export SWARM=bench SWARM_NAME=bench
  for i in $(seq "$N"); do $bin task add "task $i of the bench" > /dev/null; done
  $bin board | grep -v '^machine: ' > "$T/$be.out"
  ins=$(perf stat -x, -e instructions:u $bin board 2>&1 >/dev/null | awk -F, '/instructions/{print $1}') || ins=
  printf 'result\tswarm-board\t%s\t%s\t%s\n' "$be" "$N" "${ins:-NA}"
  ins0=$({ perf stat -x, -e instructions:u $bin no-such-command 2>&1 >/dev/null || true; } | awk -F, '/instructions:u/{print $1}') || ins0=
  [[ "$ins" =~ ^[0-9]+$ && "$ins0" =~ ^[0-9]+$ ]] && net=$((ins - ins0)) || net=NA
  printf 'result\tswarm-board-net\t%s\t%s\t%s\n' "$be" "$N" "$net"
done
cmp "$T/lean.out" "$T/hpl.out" && echo "# board: outputs equal (lean, hpl), $(wc -l < "$T/lean.out") lines" || { echo "swarm: OUTPUTS DIFFER: the board of the hpl build is not the one of the lean build: $(diff "$T/lean.out" "$T/hpl.out" | head -4 | tr '\n' ' ')" >&2; exit 90; }
M=SwarmLean/Cmd/Msgs.lean; cp "$M" "$T/Msgs.lean"; trap 'cp "$T/Msgs.lean" "$M"; rm -rf "$T"' EXIT
sed -i "s/read your messages and continue, or/read your messages and continue ($(date +%s%N)), or/" "$M"
ins=$(cd "$HERE/hpl" && perf stat -x, -e instructions:u env PATH="$PATH" lake build swarm-lean 2>&1 >/dev/null | awk -F, '/instructions:u/{print $1}') || ins=
cp "$T/Msgs.lean" "$M"; (cd "$HERE/hpl" && lake build swarm-lean) > /dev/null 2>&1 || { echo "FAIL: the rebuild of swarm-lean after restoring $M failed" >&2; exit 1; }
printf 'result\tswarm-rebuild\thpl\tlate\t%s\n' "${ins:-NA}"
B=$T/noop.log; P=(); command -v perf > /dev/null && P=(perf stat -x, -o "$T/noop.perf" -e instructions:u)
(cd "$HERE/hpl" && "${P[@]}" env PATH="$PATH" lake build swarm-lean) > "$B" 2>&1 || true
ins=$(awk -F, '/instructions:u/{print $1}' "$T/noop.perf" 2>/dev/null) || ins=
printf 'result\tswarm-noop\thpl\t-\t%s\n' "${ins:-NA}"
grep -q '^Build completed successfully' "$B" || { tail -20 "$B" >&2; echo "FAIL: the no-op lake build of swarm-lean failed (its last lines above)" >&2; exit 1; }
if grep -q 'Built ' "$B"; then
  awk '/Built / && n++ < 20 {print "noop-built\t" $0}' "$B"
  echo "FAIL: a no-op lake build of swarm-lean ran $(grep -c 'Built ' "$B") jobs (noop-built lines)" >&2; exit 1
fi
