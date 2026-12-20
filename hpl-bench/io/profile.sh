#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
. ../../bench/hplcc.sh
[ -n "${HPL:-}" ] || (cd ../.. && lake build leaner) >&2
H=${HPL:-../../.lake/build/bin/leaner}
OUT=${OUT:-../profiles/io.jsonl}
T=../../.lake/profile; mkdir -p "$T"
"$H" IoBench.lean -o "$T/io.c" --profile --decl kernel --decl gen
leanc -O3 -c ffi.c -o "$T/io-ffi.o"
leanc -O3 -DHPL_PROFILE_WRAP -c "$T/io.c" -o "$T/io.o"
leanc "$T/io.o" "$T/io-ffi.o" -Wl,--wrap=lean_alloc_small_object_core -Wl,--wrap=lean_alloc_object -o "$T/io"
HPL_PROFILE=$OUT "$T/io" "${1:-100000}" > /dev/null
echo "io: $(wc -l < "$OUT") lines"
