#!/usr/bin/env bash
. "$(dirname "$0")/../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/.."; R=$PWD
. bench/hplcc.sh
export LAKE_ARTIFACT_CACHE=false
PROGS=${PROGS:-"csv json interp cjson batdata parsercsv"}
PROFILES=${PROFILES:-"dev-O0 dev-O3 rel-O3 rel-whole rel-whole-O2"}
W=$(mktemp -d); K=0
declare -A PKG=([csv]=bench/real/hpl [json]=bench/real/hpl [interp]=bench/real/hpl [cjson]=bench/community/hpl [batdata]=bench/community/hpl [parsercsv]=bench/community/hpl)
declare -A SRC=([csv]=bench/real/lean/Csv.lean [json]=bench/real/lean/Json.lean [interp]=bench/real/lean/Interp.lean
                [cjson]=bench/community/src/JsonDriver.lean [batdata]=bench/community/src/BatDriver.lean [parsercsv]=bench/community/src/ParserDriver.lean)
declare -A MOD=([csv]=Csv [json]=Json [interp]=Interp [cjson]=JsonDriver [batdata]=BatDriver [parsercsv]=ParserDriver)
LIB=bench/community/src/CommJson/Basic.lean
FILES="${SRC[*]} $LIB"
mkdir -p "$W/orig"; cp --parents $FILES "$W/orig/"
restore() { cp -r "$W/orig/bench/." bench/; }
trap 'restore; rm -rf "$W"' EXIT

edit() {
  K=$((K + 1))
  python3 -I - "$R/${SRC[$1]}" "$R/$LIB" "$1" "$2" "$K" <<'PY'
import re, sys
src, lib, prog, ed, k = sys.argv[1:]; k = int(k)
f = lib if ed == "lib" else src
s = open(f).read(); t = s
if ed == "literal": t = re.sub(r"(def main.*?\.getD )(\d+)", lambda m: m.group(1) + str(int(m.group(2)) + 1), s, count=1, flags=re.S)
if ed == "stmt": t = re.sub(r"(def main[^\n]*\n[^\n]*\n)", r'\1  IO.eprint ""\n', s, count=1)
if ed == "newfn": t = re.sub(r"\ndef ", "\ndef hplProbe46 (a : Array (UInt32 × UInt8)) : Nat := a.foldl (fun s p => s + p.1.toNat + p.2.toNat) 0\n\ndef ", s, count=1)
if ed == "lib": t = s.replace("| bool b => mixHash 13 <|", "| bool b => mixHash %d <|" % (13 + k), 1)
if ed == "body":
    if prog == "csv": t = s.replace("if c.length != 2 then", "if c.length != 2 || d > 4000000000 then")
    elif prog == "json": t = s.replace("c == '\\r' then advance; skipWs", "c == '\\r' || c == '\\x0c' then advance; skipWs")
    elif prog == "interp": t = s.replace("m.steps + 1", "m.steps + 2")
    else: t = s.replace("1442695040888963407", "1442695040888963%03d" % (400 + k))
assert t != s, (prog, ed)
open(f, "w").write(t)
PY
}

measure() {
  local pkg=$1 exe=$2 data=$W/p.data log=$W/lake.log t
  t=$( { TIMEFORMAT='%U %S %R'; time ( cd "$pkg" && perf record -q -e instructions:u -c 1000000 -o "$data" -- lake build "$exe" > "$log" 2>&1 ) ; } 2>&1 ) || { echo "buildprofiles: lake build $exe failed in $pkg (see $log)" >&2; tail -20 "$log" >&2; exit 1; }
  grep -q 'Build completed successfully' "$log" || { echo "buildprofiles: lake build $exe did not complete" >&2; tail -20 "$log" >&2; exit 1; }
  set -- $t
  perf script -i "$data" -F comm,period 2>/dev/null | awk -v cpu="$(awk -v u=$1 -v s=$2 'BEGIN{printf "%d", (u+s)*1000}')" -v wall="$(awk -v r=$3 'BEGIN{printf "%d", r*1000}')" '
    { c = $1; n = $2;
      if (c ~ /^(lake|lake.orig|elan)$/) g = "lake"; else if (c == "lean") g = "lean"; else if (c == "hpl") g = "hpl";
      else if (c ~ /^(clang|clang-[0-9]*|cc1|cc1plus|gcc)$/) g = "cc"; else if (c ~ /^(ld|ld.lld|ld.bfd|collect2|cc|lld)$/) g = "link"; else g = "other";
      a[g] += n; tot += n }
    END { printf "lake=%d lean=%d hpl=%d cc=%d link=%d other=%d total=%d cpu=%s wall=%s\n", a["lake"], a["lean"], a["hpl"], a["cc"], a["link"], a["other"], tot, cpu, wall }' > "$W/row"
  sed -E 's/[a-z]+=//g; s/ /\t/g' "$W/row"
}
ins() { perf stat -x, -e instructions:u "$@" 2>&1 >/dev/null | awk -F, '/instructions/{print $1}'; }

for prog in $PROGS; do
  pkg=${PKG[$prog]}; exe=$prog; mod=${MOD[$prog]}
  steps="literal stmt newfn body"; [ "$prog" = cjson ] && steps="$steps lib"
  for prof in $PROFILES; do
    case $prof in
      dev-O0)  e=(-Kbuild=dev -Ksplit=auto) ;;
      dev-O3)  e=(-Kbuild=dev -Kopt=3 -Ksplit=auto) ;;
      rel-O3)  e=(-Kbuild=release -Ksplit=auto) ;;
      rel-whole)    e=(-Kbuild=release) ;;
      rel-whole-O2) e=(-Kbuild=release -Kopt=2); steps="" ;;
      *) echo "buildprofiles: unknown profile $prof" >&2; exit 2 ;;
    esac
    [ -z "${STEPS:-}" ] || steps=$STEPS
    restore
    (
      (cd "$pkg" && lake -R "${e[@]}" env true > /dev/null)
      export LAKE_CACHE_DIR=$W/cache.$prog.$prof
      rm -rf "$pkg/.lake/build"; mkdir -p "$pkg/.lake"; hplcc_stamp > "$pkg/.lake/cc-stamp"
      row=$(measure $pkg $exe) || exit 1
      printf 'prof\t%s\t%s\tclean\t%s\n' "$prog" "$prof" "$row"
      bin=$pkg/.lake/build/bin/$exe
      "$bin" > "$W/out" 2>/dev/null || true
      [ "$prog" != csv ] || sed -i 's/ [0-9]*$//' "$W/out"
      [ -f "$W/ref.$prog" ] || cp "$W/out" "$W/ref.$prog"
      cmp -s "$W/ref.$prog" "$W/out" || { echo "buildprofiles: OUTPUT MISMATCH $prog $prof" >&2; exit 1; }
      printf 'run\t%s\t%s\t%s\t%s\n' "$prog" "$prof" "$(ins "$bin")" "$(wc -c < "$bin")"
      if [ "$prof" = rel-O3 ] && [ -z "${STEPS:-}" ]; then
        INC=$(lean --print-prefix)/include; c=$(ls "$pkg"/.lake/build/ir/hpl/$mod.c)
        for o in -O3 -O0; do printf 'leanpart\t%s\t%s\t%s\t%s\n' "$prog" "$o" "$(wc -c < "$c")" "$(ins leanc $o -DNDEBUG -c "$c" -o "$W/lp.o")"; done
      fi
      for s in $steps; do
        edit "$prog" "$s"
        row=$(measure $pkg $exe) || exit 1
        printf 'prof\t%s\t%s\t%s\t%s\n' "$prog" "$prof" "$s" "$row"
      done
    )
  done
done
