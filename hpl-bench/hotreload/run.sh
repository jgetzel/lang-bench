#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -uo pipefail
cd "$(dirname "$0")/../.."
H=bench/hotreload; O=${OUT:-$PWD/.lake/hotreload}; export OUT=$O
$H/build.sh 2>/dev/null | sed 's/^/hotreload /'
fail=0; ck() { if [ "$2" = ok ]; then echo "hotreload $1 ok $3"; else echo "hotreload $1 FAIL $3"; fail=1; fi; }
out=$($O/host $O 20000 8 3:2 5:3 2>&1 </dev/null)
a=$(sed -n 's/^frame 3 before reload sum=//p' <<<"$out"); b=$(sed -n 's/^frame 3 after reload sum=\(.*\) ver=2/\1/p' <<<"$out")
[ -n "$a" ] && [ "$a" = "$b" ] && ck state-survives ok "sum=$a" || ck state-survives FAIL "before=$a after=$b"
echo "$out" | grep -q 'REFUSED v3' && ck incompatible-refused ok "" || ck incompatible-refused FAIL ""
grep -q 'closure made by v1 applied to 1.0 = 3.0' <<<"$out" && ck old-closure-keeps-old-code ok "" || ck old-closure-keeps-old-code FAIL ""
e=$(sed -n 's/^end ver=2 sum=//p' <<<"$out" | cut -d' ' -f1)
e1=$($O/host $O 20000 8 </dev/null | sed -n 's/^end ver=1 sum=//p' | cut -d' ' -f1)
e2=$(HR_START=2 $O/host $O 20000 8 </dev/null | sed -n 's/^end ver=2 sum=//p' | cut -d' ' -f1)
[ -n "$e" ] && [ "$e" != "$e1" ] && ck behaviour-changes ok "v1-only=$e1 reloaded-at-3=$e v2-from-start=$e2" || ck behaviour-changes FAIL "v1=$e1 reloaded=$e"
HR_CLOSE=1 $O/host $O 20000 8 3:2 >/dev/null 2>&1 </dev/null; rc=$?
[ $rc -ge 128 ] && ck dlclose-with-live-closure-crashes ok "exit=$rc" || ck dlclose-with-live-closure-crashes FAIL "exit=$rc"
grep '^reload v' <<<"$out" | sed 's/^/hotreload /'
[ "${1:-}" = --no-perf ] && exit $fail
$H/gamebuild.sh 2>/dev/null | sed 's/^/hotreload /'
g=$O/gamehost
$g $O/game-lean.so 20000 1 step | grep dlopen | sed 's/^/hotreload lean-lib /'; $g $O/game-hpl.so 20000 1 step | grep dlopen | sed 's/^/hotreload hpl-lib /'
ins() { perf stat -x, -e instructions:u -o /dev/stdout $g $O/game-$1.so 20000 $2 $3 2>&1 | grep instructions | cut -d, -f1; }
for lib in lean hpl; do for mode in step touch roundtrip; do
  a=$(ins $lib 1 $mode); b=$(ins $lib 21 $mode); echo "hotreload cost lib=$lib call=$mode n=20000 instructions_per_call=$(( (b - a) / 20 ))"
done; done
exit $fail
