#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT=$PWD
. bench/hplcc.sh
lake build leaner >&2
H=$PWD/.lake/build/bin/leaner; export LEAN_PATH="$PWD/.lake/build/lib/lean${LEAN_PATH:+:$LEAN_PATH}"
SRC=${SRC:-bench/annotated}; OUT=$PWD/$SRC/profiles; mkdir -p "$OUT"
T=$PWD/.lake/profile; mkdir -p "$T"
cd "$SRC"
run() {
  local name=$1 mod=$2 n=$3
  "$H" "$mod.lean" -o "$T/a-$name.c" --profile
  leanc -O3 -DHPL_PROFILE_WRAP -c "$T/a-$name.c" -o "$T/a-$name.o"
  printf '#include <lean/lean.h>\nLEAN_EXPORT lean_object* initialize_hpl_Hpl_Annot(uint8_t b, lean_object* w) { (void)b; (void)w; return lean_io_result_mk_ok(lean_box(0)); }\n' > "$T/annot_stub2.c"
  leanc -c "$T/annot_stub2.c" -o "$T/annot_stub.o"
  leanc "$T/a-$name.o" "$T/annot_stub.o" -Wl,--wrap=lean_alloc_small_object_core -Wl,--wrap=lean_alloc_object -o "$T/a-$name"
  HPL_PROFILE="$OUT/$name.jsonl" "$T/a-$name" "$n" > /dev/null
  HPL_PROFILE="$OUT/$name.2n.jsonl" "$T/a-$name" "$((2 * n))" > /dev/null
  python3 - "$name" "$n" "$OUT/$name.jsonl" "$OUT/$name.2n.jsonl" <<'P'
import sys, json, collections
name, n, f1, f2 = sys.argv[1:]
def load(f):
    d = {}
    for l in open(f):
        r = json.loads(l)
        if r["kind"] != "outside-hpl": d[(r["site"], r["event"])] = r["count"]
    return d
a, b = load(f1), load(f2)
K = {"inc": "inc", "dec": "dec", "free": "free", "unique": "uniq", "share-copy": "uniq", "grow": "uniq"}
t = collections.Counter(); sites = []
for (s, e), c in sorted(b.items()):
    if e in K and c > a.get((s, e), 0):
        t[K[e]] += c; sites.append((s, e, c))
print(f"{name} n={2 * int(n)} inc={t['inc']} dec={t['dec']} uniq={t['uniq']} free={t['free']}")
for s, e, c in sites: print(f"  {s} {e} {c}")
P
}
sel() { [ -z "$WANT" ] || [[ " $WANT " == *" $1 "* ]]; }
WANT="$*"
sel nbody && run nbody NBody 1000
sel parser && run parser Parser 100000
sel sha256 && run sha256 Sha256 65536
sel matmul && run matmul Matmul 64
sel hashmap && run hashmap HashMapBench 10000
sel qsort && run qsort QSort 10000
sel binarytrees && run binarytrees BinaryTrees 10
sel spectral && run spectral SpectralNorm 100
sel persistent && run persistent PersistentTree 10000
sel tokenizer && run tokenizer Tokenizer 20000
sel prefix && run prefix Prefix 100000
sel pipeline && run pipeline Pipeline 10000
sel zipdot && run zipdot ZipDot 10000
