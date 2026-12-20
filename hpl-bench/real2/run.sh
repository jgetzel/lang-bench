#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
JSON=0; [ "${1:-}" = --json ] && JSON=1
. ../../bench/hplcc.sh; hpl_fresh lean hpl
N=${N:-5}
CPU=${CPU:-$(taskset -pc $$ | sed 's/.*: //; s/.*[,-]//')}
if [ -z "${NOBUILD:-}" ]; then
  (cd lean && lake build) >&2; (cd hpl && lake build) >&2; cargo build --release --offline --manifest-path rust/Cargo.toml >&2
fi
SPECS="formula:1000 syncpull:50000 import:300 json:3000 lift:300000"
T=$(mktemp -d "${TMPDIR:-/tmp}/real2.XXXXXX")
bin() { case $2 in rust) echo rust/target/release/$1 ;; *) echo $2/.lake/build/bin/$1 ;; esac; }
emit() {
  local kind=$1; shift
  if [ "$JSON" = 1 ]; then
    case $kind in
      real2) printf '{"kind":"real2","program":"%s","backend":"%s","n":%s,"wall_ms":%s,"instructions":%s,"max_rss_kb":%s,"bin_stripped":%s}\n' "$@" ;;
      ratio) printf '{"kind":"ratio","program":"%s","hpl_rust_instr":%s,"hpl_rust_wall":%s,"lean_rust_instr":%s,"hpl_lean_instr":%s,"hpl_rust_rss":%s}\n' "$@" ;;
    esac
  else
    (IFS=$'\t'; echo "$kind	$*")
  fi
}
for spec in $SPECS; do
  IFS=: read -r exe n <<<"$spec"
  [[ " ${ONLY:-$exe} " == *" $exe "* ]] || continue
  for be in rust lean hpl; do
    b=$(bin "$exe" "$be")
    [ -x "$b" ] || { echo "real2: $b missing (build failed? run without NOBUILD)" >&2; exit 1; }
    taskset -c "$CPU" "$b" "$n" > "$T/$be.out" || { echo "real2: $b $n exited $?" >&2; exit 1; }
    if [ "$be" != rust ] && ! cmp -s "$T/rust.out" "$T/$be.out"; then
      echo "real2: OUTPUT MISMATCH $exe: rust vs $be" >&2; diff "$T/rust.out" "$T/$be.out" | head -5 >&2; exit 1
    fi
    min=""
    for _ in $(seq "$N"); do
      s=$(date +%s%N); taskset -c "$CPU" "$b" "$n" >/dev/null; e=$(date +%s%N)
      ms=$(( (e - s) / 1000000 )); if [ -z "$min" ] || [ "$ms" -lt "$min" ]; then min=$ms; fi
    done
    ins=$(perf stat -x, -e instructions:u taskset -c "$CPU" "$b" "$n" 2>&1 >/dev/null | awk -F, '/instructions/{print $1}')
    python3 -I ../rusage.py "$T/ru" "$b" "$n" >/dev/null; rss=$(awk '{print $2}' "$T/ru")
    strip -o "$T/stripped" "$b"; sz=$(stat -c %s "$T/stripped")
    emit real2 "$exe" "$be" "$n" "$min" "${ins:-NA}" "$rss" "$sz"
    echo "$exe $be $min ${ins:-NA} $rss" >> "$T/rows"
  done
  read -r lm li lr < <(awk -v p="$exe" '$1==p&&$2=="lean"{print $3, $4, $5}' "$T/rows")
  read -r hm hi hr < <(awk -v p="$exe" '$1==p&&$2=="hpl"{print $3, $4, $5}' "$T/rows")
  read -r rm ri rr < <(awk -v p="$exe" '$1==p&&$2=="rust"{print $3, $4, $5}' "$T/rows")
  q() { awk -v a="$1" -v b="$2" 'BEGIN{if (b+0 == 0) print "NA"; else printf "%.2f", a/b}'; }
  emit ratio "$exe" "$(q "$hi" "$ri")" "$(q "$hm" "$rm")" "$(q "$li" "$ri")" "$(q "$hi" "$li")" "$(q "$hr" "$rr")"
done
