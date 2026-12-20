#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
json=0; for a in "$@"; do case $a in --json) json=1;; *) echo "share: unknown argument $a (usage: [--json])" >&2; exit 2;; esac; done
R=$(cd "$(dirname "$0")/../.." && pwd); . "$R/bench/hplcc.sh"; export LEAN_PATH=$R/.lake/build/lib/lean
[ -n "${NOBUILD:-}" ] || (cd "$R" && { lake -q build hpl >/dev/null 2>&1 || lake build leaner >&2; })
if [ -z "${MIMALLOC:-}" ]; then
  MIMALLOC=$(nix build --inputs-from "$R" --no-link --print-out-paths nixpkgs#mimalloc nixpkgs#mimalloc.dev | tr '\n' ' ')
fi
MI_LIB=; MI_INC=; for p in $MIMALLOC; do [ -f "$p/lib/libmimalloc.a" ] && MI_LIB=$p/lib; [ -f "$p/include/mimalloc.h" ] && MI_INC=$p/include; done
[ -n "$MI_LIB" ] && [ -n "$MI_INC" ] || { echo "share: mimalloc (lib, include) not found in: $MIMALLOC" >&2; exit 1; }
T=$(mktemp -d "${TMPDIR:-/tmp}/share.XXXXXX"); echo "share: work dir $T" >&2
SH=$R/bench/share
wr() { local w=; for f in "$@"; do w="$w -Wl,--wrap=$f"; done; echo "$w"; }
W_LIBC=$(wr malloc calloc realloc); W_MI=$(wr mi_malloc mi_malloc_small mi_zalloc mi_zalloc_small mi_calloc mi_realloc); W_LEAN=$(wr lean_alloc_small_object_core)
leanc -O2 -DCOUNT_MI -DCOUNT_LEAN -c "$SH/count.c" -o "$T/count.o"
gcc -O2 -c "$SH/count.c" -o "$T/count-c.o"
gcc -O2 -DCOUNT_MI -c "$SH/count.c" -o "$T/count-mi.o"
progs="${PROGS:-$(grep -v '^#' "$SH/spec.tsv" | cut -f1 | tr '\n' ' ')}"
rec() {
  local prog=$1 be=$2 mode=$3 bin=$4; shift 4
  "$bin" "$mode" "$@" > "$T/out" 2> "$T/err" || { echo "share: $prog $be $mode failed: $(tail -2 "$T/err")" >&2; exit 1; }
  local ck; ck=$(tr -d '\n' < "$T/out"); [ -n "$ck" ] || { echo "share: $prog $be $mode printed nothing" >&2; exit 1; }
  if [ -z "${CK[$prog]:-}" ]; then CK[$prog]=$ck; elif [ "${CK[$prog]}" != "$ck" ]; then echo "share: CHECKSUM MISMATCH $prog $be $mode: $ck vs ${CK[$prog]}" >&2; exit 1; fi
  local ins al by wall=
  if [ -n "${WALL:-}" ]; then
    local i t0 ts=; for ((i = 0; i < WALL; i++)); do t0=$(date +%s%N); "$bin" "$mode" "$@" > /dev/null 2>&1; ts="$ts $(( ($(date +%s%N) - t0) / 1000 ))"; done
    wall=$(echo $ts | tr ' ' '\n' | sort -n | awk '{a[NR]=$1} END {printf "%.2f %.2f", a[int((NR+1)/2)] / 1000, a[1] / 1000}')
  fi
  ins=$(perf stat -x, -e instructions:u -o "$T/perf" "$bin" "$mode" "$@" >/dev/null 2>&1; awk -F, '/instructions/{print $1}' "$T/perf")
  "${bin}-count" "$mode" "$@" > /dev/null 2> "$T/err"
  al=$(sed -n 's/.*share-count allocs=\([0-9]*\) bytes=\([0-9]*\).*/\1/p' "$T/err" | tail -1); by=$(sed -n 's/.*share-count allocs=\([0-9]*\) bytes=\([0-9]*\).*/\2/p' "$T/err" | tail -1)
  if [ $json = 1 ]; then printf '{"bench":"share","prog":"%s","backend":"%s","mode":"%s","instr":%s,"allocs":%s,"bytes":%s,"checksum":"%s"%s}\n' "$prog" "$be" "$mode" "$ins" "$al" "$by" "$ck" "${wall:+,\"wall_ms\":${wall% *},\"wall_min_ms\":${wall#* }}"
  else printf 'share %s %s %s instr=%s allocs=%s bytes=%s checksum=%s%s\n' "$prog" "$be" "$mode" "$ins" "$al" "$by" "$ck" "${wall:+ wall_ms=${wall% *} wall_min_ms=${wall#* }}"; fi
}
declare -A CK
for prog in $progs; do
  IFS=$'\t' read -r _ params lmodes nmodes < <(awk -F'\t' -v p="$prog" '$1==p' "$SH/spec.tsv")
  [ -n "${params:-}" ] || { echo "share: no spec line for $prog" >&2; exit 1; }
  d=$T/$prog; mkdir -p "$d"; src=$(ls "$SH/$prog"/*.lean)
  cp "$R/lean-toolchain" "$d"
  lean -c "$d/lean.c" "$src"
  "$R/.lake/build/bin/leaner" "$src" -o "$d/hpl.c" ${HPLARGS:-} 2>"$d/hpl.log" || { grep -v ': note:' "$d/hpl.log" >&2; exit 1; }
  for b in lean hpl; do
    leanc -O3 -DNDEBUG -c "$d/$b.c" -o "$d/$b.o"
    leanc "$d/$b.o" -o "$d/$b"; leanc "$d/$b.o" "$T/count.o" $W_LIBC $W_MI $W_LEAN -o "$d/$b-count"
  done
  gcc -O3 -DNDEBUG -c "$SH/$prog/$prog.c" -o "$d/c.o"
  gcc -O3 -DNDEBUG -DMI -I"$MI_INC" -c "$SH/$prog/$prog.c" -o "$d/c-mi.o"
  gcc "$d/c.o" -o "$d/c" -lm; gcc "$d/c.o" "$T/count-c.o" $W_LIBC -o "$d/c-count" -lm
  gcc "$d/c-mi.o" -o "$d/c-mi" -L"$MI_LIB" -l:libmimalloc.a -lpthread -lm
  gcc "$d/c-mi.o" "$T/count-mi.o" $W_LIBC $W_MI -o "$d/c-mi-count" -L"$MI_LIB" -l:libmimalloc.a -lpthread -lm
  rr="-C opt-level=3 --check-cfg cfg(count) -L $MI_LIB -C link-arg=-Wl,--push-state,-Bstatic,-lmimalloc,--pop-state -C link-arg=-lpthread"
  rustc $rr -o "$d/rust-mi" "$SH/$prog/$prog.rs" 2>"$d/rust.log" || { cat "$d/rust.log" >&2; exit 1; }
  rustc $rr --cfg count -o "$d/rust-mi-count" "$SH/$prog/$prog.rs" 2>>"$d/rust.log"
  for m in ${lmodes//,/ }; do for b in lean hpl; do rec $prog $b $m "$d/$b" $params; done; done
  for m in ${nmodes//,/ }; do for b in c c-mi rust-mi; do rec $prog $b $m "$d/$b" $params; done; done
  echo "share: $prog checksum equal across backends and modes: ${CK[$prog]}" >&2
done
