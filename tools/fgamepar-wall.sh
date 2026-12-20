#!/usr/bin/env bash
set -u
cd "$(dirname "$0")/.."
K=${K:-10000}; N=${N:-1000}; R=${R:-7}; THREADS=${THREADS:-1 2 4}; VARS=${VARS:-"np256 live50000"}
for D in "$@"; do
  T=$PWD/fgamepar-bins/$D
  res() { grep -v '^fgame time ' "$1"; }
  "$T/natural-hpl" "$K" "$N" > "$T/out"; res "$T/out" > "$T/res.natural"
  for v in $VARS; do
    "$T/$v-lean" "$K" "$N" > "$T/out"; res "$T/out" > "$T/res.$v"
    for b in lean hpl par hplrt; do for t in $THREADS; do
      [ $b = par ] || [ $b = hplrt ] || [ "$t" = "${THREADS%% *}" ] || continue
      x=$b; [ $b != hplrt ] || x=hplrt$t
      export HPL_THREADS=$t
      ns=(); l0=$(cut -d' ' -f1 /proc/loadavg)
      for _ in $(seq "$R"); do
        "$T/$v-$x" "$K" "$N" > "$T/out"
        cmp -s <(res "$T/out") "$T/res.$v" || { echo "fgamepar-wall: RESULT MISMATCH $D $v $b threads=$t"; exit 1; }
        ns+=($(sed -n 's/^fgame time step_ns_avg=\([0-9]*\).*/\1/p' "$T/out"))
      done
      read -r mn md < <(printf '%s\n' "${ns[@]}" | sort -n | awk '{a[NR]=$1} END {print a[1], a[int((NR+1)/2)]}')
      echo "fgamepar-wall sha=$D variant=$v build=$b threads=$t balls=$K steps=$N step_ns_min=$mn step_ns_med=$md runs=$R load_before=$l0 load_after=$(cut -d' ' -f1 /proc/loadavg) checksum=$(sed -n 's/^fgame checksum //p' "$T/res.$v")"
    done; done
  done
done
