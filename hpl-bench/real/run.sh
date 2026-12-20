#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
. ../../bench/hplcc.sh; hpl_fresh lean hpl
N=${N:-5}
CPU=${CPU:-$(taskset -pc $$ | sed 's/.*: //; s/.*[,-]//')}
if [ -z "${NOBUILD:-}" ]; then (cd lean && lake build) >&2; (cd hpl && lake build) >&2; fi
SPECS="json:Json:20000 regex:Regex:3000 interp:Interp:12"
printf 'program\tbackend\tn\tms\tinstructions\tfunctions\n'
for spec in $SPECS; do
  IFS=: read -r exe mod n <<<"$spec"
  total=$(grep -E '^(LEAN_EXPORT |static )?[a-z_0-9]+\*? [A-Za-z_0-9]+\(.*\)\{$' lean/.lake/build/ir/$mod.c | grep -vc '_boxed(\|initialize_\|_init_\|(void)\|run_main\|int main')
  for be in lean hpl; do
    bin=$be/.lake/build/bin/$exe
    taskset -c "$CPU" "$bin" "$n" > "out-$exe-$be.txt" || { echo "run: $bin $n exited $?" >&2; exit 1; }
    min=""
    for _ in $(seq "$N"); do
      s=$(date +%s%N); taskset -c "$CPU" "$bin" "$n" >/dev/null; e=$(date +%s%N)
      ms=$(( (e - s) / 1000000 )); if [ -z "$min" ] || [ "$ms" -lt "$min" ]; then min=$ms; fi
    done
    ins=$(perf stat -x, -e instructions:u taskset -c "$CPU" "$bin" "$n" 2>&1 >/dev/null | awk -F, '/instructions/{print $1}')
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$exe" "$be" "$n" "$min" "${ins:-NA}" "$total"
  done
  cmp -s "out-$exe-lean.txt" "out-$exe-hpl.txt" && echo "# $exe: outputs equal ($(wc -l < out-$exe-lean.txt) lines)" || { echo "# $exe: OUTPUTS DIFFER"; diff "out-$exe-lean.txt" "out-$exe-hpl.txt" | head; exit 1; }
  rm -f "out-$exe-lean.txt" "out-$exe-hpl.txt"
done
