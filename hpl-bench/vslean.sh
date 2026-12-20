#!/usr/bin/env bash
. "$(dirname "$0")/../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
. ../bench/hplcc.sh; hpl_fresh lean hpl
[ -n "${NOBUILD:-}" ] || { (cd lean && lake build) >&2; (cd hpl && lake build) >&2; }
CPU=${CPU:-$(taskset -pc $$ | sed 's/.*: //; s/.*[,-]//')}
T=${VSLEAN_THRESHOLD:-3}; fail=0
count() { perf stat -x, -e instructions:u taskset -c "$CPU" "$1" "$2" 2>&1 >/dev/null | awk -F, '/instructions:u/{print $1}'; }
for spec in $(sed -n 's/^SPECS="\([^"]*\)".*/\1/p' gate.sh); do
  b=${spec%%:*}; n=${spec##*:}
  [ $# -eq 0 ] || [[ " $* " == *" $b "* ]] || continue
  read -r c1 _ < <(lean/.lake/build/bin/$b "$n"); read -r c2 _ < <(hpl/.lake/build/bin/$b "$n")
  [ "$c1" = "$c2" ] || { echo "vslean: checksum mismatch $b: lean '$c1' hpl '$c2'; the hpl binary is wrong" >&2; exit 2; }
  l=$(count lean/.lake/build/bin/$b "$n"); h=$(count hpl/.lake/build/bin/$b "$n")
  p=$(awk -v a="$l" -v b="$h" 'BEGIN{printf "%+.2f",(b-a)/a*100}')
  awk -v p="$p" -v t="$T" 'BEGIN{exit !(p>t)}' && fail=1
  echo "vslean bench=$b n=$n lean=$l hpl=$h hpl_over_lean_pct=$p"
done
exit $fail
