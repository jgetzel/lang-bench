#!/usr/bin/env bash
. "$(dirname "$0")/../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/.."
. bench/hplcc.sh
lake build leaner >&2
H=$PWD/.lake/build/bin/leaner; T=$PWD/.lake/rcprofile; mkdir -p "$T"
cd bench/lean
SPECS="nbody:NBody:1000 parser:Parser:1000 sha256:Sha256:4096 hashmap:HashMapBench:1000 matmul:Matmul:64 qsort:QSort:10000
binarytrees:BinaryTrees:10 spectral:SpectralNorm:100 persistent:PersistentTree:20000 tokenizer:Tokenizer:20000 prefix:Prefix:100000
pipeline:Pipeline:1000 zipdot:ZipDot:1000"
for spec in $SPECS; do
  IFS=: read -r b mod n <<<"$spec"
  [ $# -eq 0 ] || [[ " $* " == *" $b "* ]] || continue
  for variant in before after; do
    dis=(); [ $variant = before ] && dis=(-Z disable=reuse,borrow)
    f=$T/$b-$variant
    "$H" "$mod.lean" -o "$f.c" --profile "${dis[@]}" >/dev/null 2>"$f.log" || { cat "$f.log" >&2; echo "rcprofile: hpl failed on $b ($variant)" >&2; exit 2; }
    leanc -O3 -DHPL_PROFILE_WRAP -c "$f.c" -o "$f.o"
    leanc "$f.o" -Wl,--wrap=lean_alloc_small_object_core -Wl,--wrap=lean_alloc_object -o "$f"
    HPL_PROFILE="$f.jsonl" "$f" "$n" >/dev/null
    python3 -I - "$f.jsonl" "$b" "$variant" "$n" <<'EOF'
import json, sys
f, b, variant, n = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])
s = {k: 0 for k in ["inc", "dec", "free", "alloc", "reuse", "reset_unique", "reset_shared"]}
for line in open(f):
    r = json.loads(line)
    if r.get("site") == "outside-hpl": continue
    k, e = r["kind"], r["event"]
    if k == "inc" and e == "inc": s["inc"] += r["count"]
    elif k == "dec": s["dec" if e == "dec" else "free"] += r["count"]
    elif k in ("alloc", "box") and e in ("alloc", "reuse"): s[e] += r["count"]
    elif k == "reset": s["reset_" + e] += r["count"]
print("rcprofile bench=%s variant=%s n=%d %s per_n_inc=%.2f per_n_dec=%.2f per_n_alloc=%.2f" % (b, variant, n,
      " ".join("%s=%d" % kv for kv in s.items()), s["inc"] / n, s["dec"] / n, s["alloc"] / n))
EOF
  done
done
