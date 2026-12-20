#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/.."
for a in "$@"; do case $a in --label=*) export LB_LABEL=${a#--label=} ;; *) echo "usage: tools/walltime.sh [--label=host|cpu]" >&2; exit 2 ;; esac; done
: "${HPL:?}"
export RUNS=${RUNS:-7} W=${W:-$HOME/hpl-bench/walltime-build}
rm -rf "$W"
label=$(tools/label.sh) || exit 2
stamp=$(date +%F-%H%M)-$label
OUT=$PWD/results/$stamp.tsv META=$PWD/results/$stamp.meta.tsv
HPL_ROOT=$(cd "$(dirname "$HPL")/../../.." && pwd)
tools/walltime-build.sh || exit 1
sleep ${SETTLE:-30}
meta() { printf '%s\t%s\n' "$1" "$2" >> "$META"; }
: > "$META"
meta date "$(date -Is)"; meta host "$label"; meta cpu "$(sed -n 's/^model name\t: //p' /proc/cpuinfo | head -1)"
meta load_start "$(cut -d' ' -f1-3 /proc/loadavg)"; meta runs "$RUNS interleaved, median and min"; meta pinned no
meta version_lean "$(lean --version)"; meta version_hpl "$HPL at $(git -C "$HPL_ROOT" rev-parse HEAD), binary sha256 $(sha256sum "$HPL" | cut -c1-12)"
meta version_rustc "$(rustc --version)"; meta version_clang "$(clang --version | head -1)"; meta version_hpl_cc "$(cd "$HPL_ROOT" && lake query leanercc)"
meta flags_hpl "leaner --runtime leaner (the default) and leaner --runtime leaner -Z typed; leanc -O3 -DNDEBUG -c, then leanc link, with the toolchain of lake query leanercc (release link flags, ThinLTO runtime)"
meta flags_rust "rustc --edition 2021 -C opt-level=3 (cargo's release profile)"
python3 tools/walltime.py "$W" "$RUNS" "$OUT"
rc=$?
meta load_end "$(cut -d' ' -f1-3 /proc/loadavg)"
echo "# records: $OUT"
exit $rc
