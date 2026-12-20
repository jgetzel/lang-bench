#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/.."
. ../bench/hplcc.sh; hpl_fresh lean hpl annotated
N=${N:-5}; json=0; [ "${1:-}" = --json ] && { json=1; shift; }
if [ -z "${NOBUILD:-}" ]; then (cd lean && lake build) >&2; (cd hpl && lake build) >&2; (cd annotated && lake build) >&2; (cd rust && cargo build --release) >&2; fi
SPECS="nbody:5000000 parser:10000000 sha256:16777216 hashmap:10000000 matmul:512 qsort:1000000 binarytrees:16 spectral:1000 persistent:1000000 tokenizer:2000000 prefix:16777216 pipeline:1000000 zipdot:1000000"
best() { local ck="" min=""; for _ in $(seq "$N"); do read -r c ns < <("$1" "$2"); [ -z "$ck" ] && ck=$c; [ "$c" = "$ck" ] || { echo "nondeterministic checksum in $1" >&2; exit 1; }; { [ -z "$min" ] || [ "$ns" -lt "$min" ]; } && min=$ns; done; echo "$ck $min"; }
ins() { perf stat -x, -e instructions:u "$1" "$2" 2>&1 >/dev/null | awk -F, '/instructions/{print $1}'; }
for spec in $SPECS; do
  name=${spec%%:*}; n=${spec##*:}
  [ $# -eq 0 ] || [[ " $* " == *" $name "* ]] || continue
  bins=(lean/.lake/build/bin/$name hpl/.lake/build/bin/$name annotated/.lake/build/bin/$name rust/target/release/$name)
  ms=(); cks=(); is=()
  for b in "${bins[@]}"; do read -r c t < <(best "$b" "$n"); cks+=("$c"); ms+=("$(awk -v t="$t" 'BEGIN{printf "%.1f", t/1e6}')"); is+=("$(ins "$b" "$n" || echo NA)"); done
  for c in "${cks[@]}"; do [ "$c" = "${cks[0]}" ] || { echo "CHECKSUM MISMATCH $name: ${cks[*]}" >&2; exit 1; }; done
  if [ $json = 1 ]; then printf '{"bench":"%s","n":%s,"ms":{"lean":%s,"hpl":%s,"annotated":%s,"rust":%s},"instr":{"lean":"%s","hpl":"%s","annotated":"%s","rust":"%s"}}\n' "$name" "$n" "${ms[@]}" "${is[@]}"
  else printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$name" "$n" "${ms[@]}" "${is[@]}"; fi
done
