#!/usr/bin/env bash
# tools/ship-hpl.sh [HPL-REPO]: refresh hpl-ship/ (bin/leaner, lib/lean, COMMIT) from a built checkout (default ~/workspace/high-perf-lean),
# then probe: hpl must compile a program that imports Leaner.Annot against the copied library with no abi.mismatch (tools/hpl-probe.sh).
# Run it again whenever hpl changes: run.sh refuses a copy whose COMMIT or probe is wrong (#1317).
set -eu
cd "$(dirname "$0")/.."
R=${1:-$HOME/workspace/high-perf-lean}
[ -x "$R/.lake/build/bin/leaner" ] || { echo "ship-hpl: no built hpl in $R (lake build leaner)"; exit 2; }
[ -z "$(git -C "$R" status --porcelain --untracked-files=no)" ] || echo "ship-hpl: warning: $R has uncommitted changes; COMMIT is HEAD only"
mkdir -p hpl-ship/bin hpl-ship/lib
cp -f "$R/.lake/build/bin/leaner" hpl-ship/bin/hpl.new && mv -f hpl-ship/bin/hpl.new hpl-ship/bin/leaner
rm -rf hpl-ship/lib/lean; cp -r "$R/.lake/build/lib/lean" hpl-ship/lib/lean
rm -rf hpl-ship/tools hpl-ship/runtime; mkdir -p hpl-ship/tools hpl-ship/runtime/leanrt   # run.sh builds hpl's C with the toolchain hpl's lakefile resolves (release link, ThinLTO runtime): same files, same cache key
cp -r "$R/tools/cc" hpl-ship/tools/
rm -rf hpl-ship/runtime/platform hpl-ship/third-party hpl-ship/at; mkdir -p hpl-ship/third-party hpl-ship/at/ship/bin
cp -r "$R/runtime/platform" hpl-ship/runtime/platform; cp -r "$R/third-party/mimalloc-v3.4.5" hpl-ship/third-party/
cp -f hpl-ship/bin/leaner hpl-ship/at/ship/bin/leaner
for f in leanrt.sh patches; do cp -r "$R/runtime/leanrt/$f" hpl-ship/runtime/leanrt/; done
cp "$R/lean-toolchain" "$R/lakefile.lean" "$R/lake-manifest.json" hpl-ship/
git -C "$R" rev-parse HEAD > hpl-ship/COMMIT
HPL=$PWD/hpl-ship/bin/leaner LEANER_LEAN_PATH=$PWD/hpl-ship/lib/lean nix develop -c tools/hpl-probe.sh
echo "ship-hpl: hpl-ship is $(cat hpl-ship/COMMIT | cut -c1-9), probe ok"
