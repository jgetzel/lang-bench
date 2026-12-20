#!/usr/bin/env bash
set -uo pipefail
W=$HOME/.cache/nn1289; R=$W/res; mkdir -p "$R"
waitload() { for _ in $(seq 240); do awk '{exit !($1<2)}' /proc/loadavg && return 0; sleep 5; done; echo "load stayed over 2 before $1" >&2; }
cat > "$W/hpl-nn" <<EOF
#!/bin/sh
exec $W/hpl/.lake/build/bin/leaner "\$@" -Z disable=native,namerules
EOF
chmod +x "$W/hpl-nn"
lb() { (cd "$W/lang-bench" && nix develop "$W/lang-bench" -c env LB_WAIT_LOAD=1.9 LB_WAIT_MAX=1200 "$@"); }
echo "start $(date +%T) load $(cut -d' ' -f1-3 /proc/loadavg)" > "$R/log"
waitload control-before; lb ./run.sh deriv json c > "$R/c-before.tsv" 2> "$R/c-before.err"; echo "c-before done $(date +%T) load $(cut -d' ' -f1 /proc/loadavg)" >> "$R/log"
waitload real; (cd "$W/hpl" && bench/nn-wall.sh time "$W/out") > "$R/real.tsv" 2> "$R/real.err"; echo "real done $(date +%T)" >> "$R/log"
waitload hpl-default; lb env HPL="$W/hpl/.lake/build/bin/leaner" ./run.sh hpl > "$R/hpl-default.tsv" 2> "$R/hpl-default.err"; echo "hpl default done $(date +%T)" >> "$R/log"
waitload hpl-nn; lb env HPL="$W/hpl-nn" LEANER_LEAN_PATH="$W/hpl/.lake/build/lib/lean" ./run.sh hpl > "$R/hpl-nn.tsv" 2> "$R/hpl-nn.err"; echo "hpl nn done $(date +%T)" >> "$R/log"
waitload control-after; lb ./run.sh deriv json c > "$R/c-after.tsv" 2> "$R/c-after.err"; echo "c-after done $(date +%T)" >> "$R/log"
echo "all done $(date +%T)" >> "$R/log"
