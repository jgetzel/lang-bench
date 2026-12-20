#!/usr/bin/env bash
set -uo pipefail
out=$(realpath -m "$1"); mkdir -p "$out"; cd "$(dirname "$0")/.."; ROOT=$PWD; LB=${LB:-$HOME/workspace/lang-bench}
. bench/hplcc.sh
lake build leaner >&2
git rev-parse HEAD > "$out/COMMIT"
i=0
for mode in "default:" "nonative-c:-Z disable=native" "nonamerules:-Z disable=namerules" "nn:-Z disable=native,namerules"; do
  name=${mode%%:*}; args=${mode#*:}
  printf '#!/bin/sh\nexec %s/.lake/build/bin/leaner "$@" %s\n' "$ROOT" "$args" > "$out/hpl-$name"; chmod +x "$out/hpl-$name"
  for s in real real2; do
    rm -rf bench/$s/hpl/.lake/build
    (cd bench/$s/lean && lake build >&2) && (cd bench/$s/hpl && lake build -R "-Kargs=$args" >&2 && lake -R env true > /dev/null) && NOBUILD=1 N=1 bench/$s/run.sh > "$out/$s-$name.tsv" 2> "$out/$s-$name.err"
  done
  (cd "$LB" && RUNS=1 HPL="$out/hpl-$name" LEANER_LEAN_PATH="$ROOT/.lake/build/lib/lean" ./run.sh hpl > "$out/lb-$name.tsv" 2> "$out/lb-$name.err")
done
(cd "$LB" && RUNS=1 ./run.sh lean > "$out/lb-lean.tsv" 2> "$out/lb-lean.err")
echo "done $(date +%T)" > "$out/DONE"
