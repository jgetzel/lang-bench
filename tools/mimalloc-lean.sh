#!/usr/bin/env bash
# tools/mimalloc-lean.sh OUTDIR: builds libmimalloc-lean.a, the mimalloc of Lean's runtime (tag and flags read from the toolchain and
# high-perf-lean's runtime/leanrt/leanrt.sh: tag v3.4.5, -O3 -DNDEBUG -DMI_SECURE=0 -DMI_MAX_ALIGN_SIZE=8) with malloc and free overridden
# (-DMI_MALLOC_OVERRIDE; the nix clang that builds the C rows, the toolchain's own has no headers) so that C and Rust programs linked with it allocate through the same mimalloc code hpl does. Static: no LD_PRELOAD.
# Prints one line, the version record, on stdout. Needs the tarball in ~/.cache/hpl-leanrt/dl (leanrt.sh fetches it) or the network.
set -euo pipefail
OUT=$1; MI_TAG=${MI_TAG:-v3.4.5}
T=$(dirname "$(dirname "$(elan which lean)")")
grep -q "MI_MALLOC_VERSION 30405" "$T/include/lean/mimalloc.h" || { echo "mimalloc-lean: the toolchain's mimalloc.h is not 3.4.5" >&2; exit 1; }
TAR=$HOME/.cache/hpl-leanrt/dl/mimalloc-$MI_TAG.tar.gz
[ -s "$TAR" ] || { mkdir -p "$(dirname "$TAR")"; curl -fsSL -o "$TAR" "https://github.com/microsoft/mimalloc/archive/refs/tags/$MI_TAG.tar.gz"; }
mkdir -p "$OUT/src"; tar xzf "$TAR" -C "$OUT/src" --strip-components 1
FLAGS="-O3 -DNDEBUG -DMI_SECURE=0 -DMI_MAX_ALIGN_SIZE=8 -DMI_MALLOC_OVERRIDE -Wno-unused-function -ftls-model=local-exec -fPIC"
clang $FLAGS -I "$OUT/src/include" -c "$OUT/src/src/static.c" -o "$OUT/mimalloc.o"
rm -f "$OUT/libmimalloc-lean.a"; ar rcs "$OUT/libmimalloc-lean.a" "$OUT/mimalloc.o"
echo "mimalloc $MI_TAG (sha256 $(sha256sum "$TAR" | cut -c1-12)) clang $(clang --version | head -1 | cut -c1-40) $FLAGS"
