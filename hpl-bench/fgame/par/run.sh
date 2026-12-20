#!/usr/bin/env bash
. "$(dirname "$0")/../../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/../../.."; ROOT=$PWD; . bench/hplcc.sh; . bench/hwc.sh
K=${1:-10000}; N=${2:-1000}; R=${R:-7}; F1=${F1:-100}; F2=${F2:-300}; THREADS=${THREADS:-1 2 4}
T=$ROOT/.lake/fgamepar; P=$ROOT/bench/fgame/par
NPL=${NPL:-$((5 * K))}; VARS="np256 live$NPL"
if [ -z "${NOBUILD:-}" ]; then
  (lake -q build hpl LeanerPar >/dev/null 2>&1 || lake build leaner LeanerPar >&2)
  export LEAN_PATH=$ROOT/.lake/build/lib/lean${LEAN_PATH:+:$LEAN_PATH}
  mkdir -p "$T"
  leanc -c tests/shared/annot_stub.c -o "$T/stub.o"
  leanc -O2 -c bench/game/cascade.c -o "$T/count.o"
  leanc -O3 -DNDEBUG -c .lake/build/ir/LeanerPar.c -o "$T/LeanerPar.o"
  leanc -O2 -c "$P/count-hpl.c" -o "$T/count-hpl.o"
  WRAP=(-Wl,--wrap=lean_dec_ref_cold -Wl,--wrap=mi_free -Wl,--wrap=lean_alloc_object -Wl,--wrap=lean_alloc_small_object_core -Wl,--wrap=lean_io_mono_nanos_now)
  cp bench/fgame/Natural.lean "$T/Natural.lean"
  python3 "$P/variant.py" bench/fgame/Natural.lean "$T/Np256.lean"
  python3 "$P/variant.py" bench/fgame/Natural.lean "$T/Live$NPL.lean" "$NPL" live
  for v in natural $VARS; do
    f=$T/${v^}.lean
    lean -c "$T/$v-lean.c" "$f"
    bs="lean hpl"; [ $v = natural ] || bs="$bs par"
    for b in hpl par; do
      [ $b = hpl ] || [ $v != natural ] || continue
      .lake/build/bin/leaner "$f" -o "$T/$v-$b.c" --strict -Z allow-boxed -Z enable=par-rt $([ $b = par ] || echo -Z disable=par) 2>"$T/$v-$b.log" \
        || { grep -v ': note:' "$T/$v-$b.log" >&2; echo "fgamepar: hpl refused $f" >&2; exit 1; }
    done
    [ $v = natural ] || grep -q '^static [a-z0-9_]* hpl_par_[A-Za-z0-9_]*physics' "$T/$v-par.c" || { echo "fgamepar: no join driver for physics in $T/$v-par.c" >&2; exit 1; }
    for b in $bs; do
      leanc -O3 -DNDEBUG -c "$T/$v-$b.c" -o "$T/$v-$b.o"
      leanc "$T/$v-$b.o" "$T/stub.o" "$T/LeanerPar.o" -o "$T/$v-$b"
      leanc "$T/$v-$b.o" "$T/stub.o" "$T/LeanerPar.o" "$T/count.o" "${WRAP[@]}" -o "$T/$v-$b-count"
    done
    [ $v = natural ] || for t in $THREADS; do for al in mimalloc platform; do
      o=$T/$v-hplrt$t; [ $al = mimalloc ] || o=$o-count
      .lake/build/bin/leaner "$f" -o "$o.c" --strict -Z allow-boxed -Z enable=par-rt --runtime leaner -Z allow-rt \
        --allocator $al --threads $((t - 1)) 2>"$o.log" || { grep -v ': note:' "$o.log" >&2; echo "fgamepar: leaner --runtime leaner refused $f" >&2; exit 1; }
      leanc -O3 -DNDEBUG -c "$o.c" -o "$o.o"
      if [ $al = mimalloc ]; then leanc "$o.o" "$T/stub.o" "$T/LeanerPar.o" -o "$o"
      else leanc "$o.o" "$T/stub.o" "$T/LeanerPar.o" "$T/count-hpl.o" -Wl,--wrap=malloc -Wl,--wrap=clock_gettime -o "$o"; fi
    done; done
  done
fi
res() { grep -v '^fgame time ' "$1"; }
"$T/natural-hpl" "$K" "$N" > "$T/out"; res "$T/out" > "$T/res.natural"
for v in $VARS; do
  "$T/$v-lean" "$K" "$N" > "$T/out"; res "$T/out" > "$T/res.$v"
  [ $v != np256 ] || cmp -s "$T/res.natural" "$T/res.$v" || { echo "fgamepar: np256 differs from Natural.lean:" >&2; diff "$T/res.natural" "$T/res.$v" >&2; exit 1; }
  for b in lean hpl par hplrt; do for t in $THREADS; do
    [ $b = par ] || [ $b = hplrt ] || [ "$t" = "${THREADS%% *}" ] || continue
    x=$b; [ $b != hplrt ] || x=hplrt$t
    export HPL_THREADS=$t
    ns=(); for _ in $(seq "$R"); do
      "$T/$v-$x" "$K" "$N" > "$T/out"
      cmp -s <(res "$T/out") "$T/res.$v" || { echo "fgamepar: RESULT MISMATCH $v $b threads=$t:" >&2; diff <(res "$T/out") "$T/res.$v" >&2; exit 1; }
      ns+=($(sed -n 's/^fgame time step_ns_avg=\([0-9]*\).*/\1/p' "$T/out"))
    done
    read -r mn md < <(printf '%s\n' "${ns[@]}" | sort -n | awk '{a[NR]=$1} END {print a[1], a[int((NR+1)/2)]}')
    "$T/$v-$x-count" "$K" "$N" > /dev/null 2> "$T/err"
    al=$(sed -n 's/^game frame f=\([0-9]*\) .* allocs=\([0-9]*\) .*/\1 \2/p' "$T/err" | awk -v n="$N" '$1 >= int(n / 10) { a[++m] = $2 } END { asort(a); print a[int((m + 1) / 2)] + 0 }')
    i1=$(hwc_run "$T/$v-$x" "$K" "$F1" | cut -d' ' -f2); i2=$(hwc_run "$T/$v-$x" "$K" "$F2" | cut -d' ' -f2)
    [[ "$i1$i2" =~ ^[0-9]+$ ]] || { echo "fgamepar: perf gave no instruction count; run inside the nix shell of the header (perf_event_paranoid <= 2)" >&2; exit 2; }
    echo "fgamepar variant=$v build=$b threads=$t balls=$K steps=$N instr_per_step=$(( (i2 - i1) / (F2 - F1) )) allocs_p50=$al step_ns_min=$mn step_ns_med=$md runs=$R checksum=$(sed -n 's/^fgame checksum //p' "$T/res.$v")"
  done; done
done
