#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/../.."; ROOT=$PWD; . bench/hplcc.sh; . bench/hwc.sh
N=${1:-3000}; R=${R:-7}; F1=${F1:-300}; F2=${F2:-900}; KS=${KS:-1000 10000 100000}; THREADS=${THREADS:-1 2 4}
T=$ROOT/.lake/platpar; P=$ROOT/bench/platformer
if [ -z "${NOBUILD:-}" ]; then
  (lake -q build hpl LeanerPar >/dev/null 2>&1 || lake build leaner LeanerPar >&2)
  export LEAN_PATH=$ROOT/.lake/build/lib/lean${LEAN_PATH:+:$LEAN_PATH}
  mkdir -p "$T"
  leanc -c tests/shared/annot_stub.c -o "$T/stub.o"
  leanc -O2 -c bench/game/cascade.c -o "$T/count.o"
  leanc -O3 -DNDEBUG -c .lake/build/ir/LeanerPar.c -o "$T/LeanerPar.o"
  leanc -O2 -c bench/fgame/par/count-hpl.c -o "$T/count-hpl.o"
  WRAP=(-Wl,--wrap=lean_dec_ref_cold -Wl,--wrap=mi_free -Wl,--wrap=lean_alloc_object -Wl,--wrap=lean_alloc_small_object_core -Wl,--wrap=lean_io_mono_nanos_now)
  cp "$P/Join.lean" "$P/Old.lean" "$T/"
  lk() { leanc "$T/$1.o" "$T/stub.o" "$T/LeanerPar.o" -o "$T/$1"; }
  lkc() { leanc "$T/$1.o" "$T/stub.o" "$T/LeanerPar.o" "$T/count.o" "${WRAP[@]}" -o "$T/$1-count"; }
  hp() {
    n=$1; f=$2; shift 2
    .lake/build/bin/leaner "$T/$f.lean" -o "$T/$n.c" --strict -Z allow-boxed -Z enable=par-rt "$@" 2>"$T/$n.log" \
      || { grep -v ': note:' "$T/$n.log" | head -30 >&2; echo "platpar: hpl refused $f ($n)" >&2; exit 1; }
    leanc -O3 -DNDEBUG -c "$T/$n.c" -o "$T/$n.o"
  }
  hp old Old; lk old; lkc old
  hp serial Join -Z disable=par; lk serial; lkc serial
  hp par Join; lk par; lkc par
  grep -q '^static [a-z0-9_]* hpl_par_[A-Za-z0-9_]*update' "$T/par.c" || { echo "platpar: no join driver for update in $T/par.c" >&2; exit 1; }
  lean -c "$T/lean.c" "$T/Join.lean"; leanc -O3 -DNDEBUG -c "$T/lean.c" -o "$T/lean.o"; lk lean; lkc lean
  for t in $THREADS; do
    hp hplrt$t Join --runtime leaner -Z allow-rt --threads $((t - 1))
    lk hplrt$t
    leanc "$T/hplrt$t.o" "$T/stub.o" "$T/LeanerPar.o" "$T/count-hpl.o" -Wl,--wrap=malloc -Wl,--wrap=clock_gettime -o "$T/hplrt$t-count"
  done
fi
for K in $KS; do
  "$T/old" "$K" "$N" > "$T/out"; ref=$(sed -n 's/^bench checksum //p' "$T/out")
  row() {
    b=$1; t=$2; x=$3
    export HPL_THREADS=$t
    ns=(); for _ in $(seq "$R"); do
      "$T/$x" "$K" "$N" > "$T/out"
      [ "$(sed -n 's/^bench checksum //p' "$T/out")" = "$ref" ] || { echo "platpar: RESULT MISMATCH $b threads=$t balls=$K" >&2; exit 1; }
      ns+=($(sed -n 's/^bench step_ns_avg //p' "$T/out"))
    done
    read -r mn md < <(printf '%s\n' "${ns[@]}" | sort -n | awk '{a[NR]=$1} END {print a[1], a[int((NR+1)/2)]}')
    "$T/$x-count" "$K" "$N" > /dev/null 2> "$T/err"
    al=$(sed -n 's/^game frame f=\([0-9]*\) .* allocs=\([0-9]*\) .*/\1 \2/p' "$T/err" | awk -v n="$N" '$1 >= int(n / 10) { a[++m] = $2 } END { asort(a); print a[int((m + 1) / 2)] + 0 }')
    i1=$(hwc_run "$T/$x" "$K" "$F1" | cut -d' ' -f2); i2=$(hwc_run "$T/$x" "$K" "$F2" | cut -d' ' -f2)
    [[ "$i1$i2" =~ ^[0-9]+$ ]] || { echo "platpar: perf gave no instruction count; run inside the nix shell of the header (perf_event_paranoid <= 2)" >&2; exit 2; }
    echo "platpar build=$b threads=$t balls=$K steps=$N instr_per_step=$(( (i2 - i1) / (F2 - F1) )) allocs_p50=$al step_ns_min=$mn step_ns_med=$md runs=$R checksum=$ref"
  }
  row old 1 old; row lean 1 lean; row serial 1 serial
  for t in $THREADS; do row par $t par; done
  for t in $THREADS; do row hplrt $t hplrt$t; done
done
