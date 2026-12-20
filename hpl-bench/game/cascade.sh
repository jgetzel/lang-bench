#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"; . ../../bench/hplcc.sh
which=$1; shift
case $which in lean) o=.lake/build/ir/Game.c.o.export; (lake build >&2);; hpl) o=hpl/.lake/build/ir/hpl/Game.o; (cd hpl && lake build -R >&2);;
  hpl-defer) o=hpl/.lake/Game-defer.o; (cd hpl && lake build -R -K defer="${DEFER:-10000}" && cp .lake/build/ir/hpl/Game.o .lake/Game-defer.o && lake build -R) >&2;; *) echo "usage: $0 lean|hpl|hpl-defer [N FRAMES K]" >&2; exit 2;; esac
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
leanc -O2 -c cascade.c -o "$T/c.o"
leanc -c ../../tests/shared/annot_stub.c -o "$T/stub.o"
leanc "$o" "$T/c.o" "$T/stub.o" -Wl,--wrap=lean_dec_ref_cold -Wl,--wrap=mi_free -Wl,--wrap=lean_alloc_object -Wl,--wrap=lean_alloc_small_object_core -Wl,--wrap=lean_io_mono_nanos_now -o "$T/game"
"$T/game" "$@" > /dev/null
