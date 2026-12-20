#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
. "$(dirname "$0")/../../bench/hplcc.sh"
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
W=${FFI_PROGRAMS_DIR:-$ROOT/.lake/ffi-programs}; mkdir -p "$W"
HEX=${HEX:-$HOME/.cache/breadth-pkgs/hex-all}
RT_PIN_hexgf2=398
facet='nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]'
head_() {
  cat <<EOF
import Lake
open Lake DSL System
package $1 where
  moreLinkArgs := #["-Wl,--gc-sections"]
def leanerConfig : Lean.NameMap String := match get_config? args with | some v => (∅ : Lean.NameMap String).insert \`args v | none => ∅
require leaner from "$ROOT" with leanerConfig
module_data leanerO : FilePath
module_facet leanerArgs (mod : Module) : Option (Array String) := return .pure (some #[])
EOF
}
lake_hexgf2() {
  head_ hexgf2
  cat <<EOF
lean_lib HexBasic where
  srcDir := "$HEX"
  roots := #[\`HexBasic]
  globs := #[.submodules \`HexBasic, .one \`HexBasic]
  $facet
lean_lib HexGF2 where
  srcDir := "$HEX"
  roots := #[\`HexGF2]
  globs := #[.submodules \`HexGF2, .one \`HexGF2]
  $facet
lean_exe bench_HexGF2Bench where
  srcDir := "$HEX/bench"
  root := \`HexGF2Bench
  moreLinkArgs := #["@.lake/build/leaner-link.args", "@.lake/build/hpl-link-HexGF2Bench.args"]
  $facet
EOF
  sed "s#@LIBS@#$(dirname "$HEX")/hex-libs#g" "$(dirname "$0")/breadth/hex-all.lake"
}
run() {
  local p=$1 exe=$2; shift 2
  for v in lean hpl; do
    mkdir -p "$W/$p/$v"; "lake_$p" > "$W/$p/$v/lakefile.lean.new"
    cmp -s "$W/$p/$v/lakefile.lean.new" "$W/$p/$v/lakefile.lean" 2> /dev/null && rm "$W/$p/$v/lakefile.lean.new" || mv "$W/$p/$v/lakefile.lean.new" "$W/$p/$v/lakefile.lean"
    cp "$ROOT/lean-toolchain" "$W/$p/$v/"
    a=; [ $v = hpl ] && a="--runtime leaner -Z allow-rt --explain"
    (cd "$W/$p/$v" && lake build -R "-Kargs=$a" "$exe" > build.log 2>&1) || { tail -30 "$W/$p/$v/build.log" >&2; echo "FAIL: ffi-programs: $p does not build ($v)" >&2; exit 1; }
  done
  for args in "$@"; do
    for v in lean hpl; do
      rc=0; (cd "$W/$p" && TZ=UTC "./$v/.lake/build/bin/$exe" $args > "$v.out" 2> "$v.err" < /dev/null) || rc=$?; echo "rc=$rc" >> "$W/$p/$v.out"
      ins=$(cd "$W/$p" && TZ=UTC perf stat -x, -e instructions:u "./$v/.lake/build/bin/$exe" $args 2>&1 >/dev/null < /dev/null | awk -F, '/instructions/{print $1}') || ins=
      printf 'result\tffi-%s\t%s\t%s\t%s\n' "$p" "$v" "$args" "${ins:-NA}"
    done
    cmp "$W/$p/lean.out" "$W/$p/hpl.out" || { diff "$W/$p/lean.out" "$W/$p/hpl.out" | head >&2 || true; echo "FAIL: ffi-programs: $p $args: outputs differ" >&2; exit 1; }
  done
  printf 'wraps\t%s\t%s\n' "$p" "$(sed 's/^-Wl,--wrap=//' "$W/$p/hpl/.lake/build/hpl-link-"*.args | tr '\n' ' ')"
  r=$(cat "$W/$p/hpl/.lake/build/ir/hpl/"*.log | awk '/^rt n=/{sub("n=","",$2); s+=$2} END{print s+0}')
  pin=RT_PIN_$p
  printf 'rt\t%s\tn=%s\tpin=%s\n' "$p" "$r" "${!pin}"
  [ "$r" -le "${!pin}" ] || { echo "FAIL: ffi-programs: $p takes $r symbols from Lean's runtime, pinned ${!pin} (the rt records in $W/$p/hpl/.lake/build/ir/hpl/*.log)" >&2; exit 1; }
}
if [ -d "$HEX" ]; then mkdir -p "$HEX/bench"; cp "$(dirname "$0")"/hex-all/*.lean "$HEX/bench/"; run hexgf2 bench_HexGF2Bench "3000 1" "64 400" "200 1"; else echo "# hexgf2: skipped, no $HEX (tools/breadth/hex-all.sh)"; fi
