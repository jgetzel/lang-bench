#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -uo pipefail
HPLDIR=$(cd "$(dirname "$0")/../.." && pwd); BREADTH=$(cd "$(dirname "$0")/breadth" && pwd)
[ -n "${HPL_NIX_ENV:-}" ] || exec nix develop "$HPLDIR" -c "$0" "$@"
G=$(cd "$HPLDIR" && lake query leanercc) || exit 2; export PATH=$G/bin:$PATH LEAN_CC=$G/bin/leaner-cc
PKG=""; OUT=""; DRIVER=""; ONLY="all"; BUILD=1; PRE=0; DEPS=(); EXTC=()
while [ $# -gt 0 ]; do case $1 in
  --out) OUT=$2; shift 2;; --dep) DEPS+=("$(cd "${2%%:*}" && pwd)$([[ $2 == *:* ]] && echo ":${2#*:}")"); shift 2;; --extern-c) EXTC+=("$(cd "$2" && pwd)"); shift 2;; --driver-import) DRIVER=$2; shift 2;; --only) ONLY=$2; shift 2;; --no-build) BUILD=0; shift;; --precompile) PRE=1; shift;;
  -*) echo "breadth: unknown flag $1 (see the header of bench/community/breadth.sh)" >&2; exit 2;;
  *) PKG=$(cd "$1" && pwd); shift;;
esac; done
[ -n "$PKG" ] || { echo "usage: bench/community/breadth.sh PKGDIR [--dep DEPDIR]... [--extern-c CDIR]... [--out DIR] [--driver-import MODULE] [--only lib|programs] [--no-build] [--precompile]" >&2; exit 2; }
NAME=$(basename "$PKG"); OUT=${OUT:-${TMPDIR:-/tmp}/breadth-$NAME}; mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd)
TOOLCHAIN=$(cat "$PKG/lean-toolchain")
[ "$TOOLCHAIN" = "$(cat "$HPLDIR/lean-toolchain")" ] || echo "breadth: warning: $NAME wants $TOOLCHAIN, hpl is $(cat "$HPLDIR/lean-toolchain")" >&2
HPLBIN=$HPLDIR/.lake/build/bin/leaner
[ -x "$HPLBIN" ] || { echo "breadth: build hpl first: (cd $HPLDIR && lake build leaner)" >&2; exit 2; }
T() { timeout "${BREADTH_TIMEOUT:-1800}" "$@"; }

libs=$(cd "$PKG" && for d in */; do d=${d%/}; case $d in .*|scripts|docs|bench|test|tests) continue;; esac
  [ -n "$(find "$d" -name '*.lean' -print -quit)" ] && echo "$d"; done)
liblist() { local base=${1%%:*} only=""; [[ $1 == *:* ]] && only=",${1#*:},"; (cd "$base" && for d in */; do d=${d%/}; case $d in .*|scripts|docs|bench|test|tests|examples|Examples|lookup|util|data|browser-tests|static-web|vendored-js) continue;; esac
  [ -z "$only" ] || [[ $only == *",$d,"* ]] || continue
  [ -n "$(find "$d" -name '*.lean' -print -quit)" ] && printf '%s\t%s\n' "$d" "$base"; done); }
deplibs=$( { for d in "${DEPS[@]}"; do liblist "$d"; done; } | awk -F'\t' -v own="$(echo $libs)" 'BEGIN{n=split(own,a," "); for(i=1;i<=n;i++) seen[a[i]]=1} !seen[$1]++')
progs=$(cd "$PKG" && grep -rlE '^((public|unsafe|private|noncomputable) )*def main' --include='*.lean' . | grep -v lakefile | grep -v '^\./\.lake/' | sed 's#^\./##' | sort)
progat() { local p; for p in $progs; do [ "$PKG/$p" = "$1" ] && return 0; done; return 1; }
progunder() { local p; for p in $progs; do [[ $PKG/$p == "$1"/* ]] && return 0; done; return 1; }
subglobs() {
  progunder "$1/$2" || { echo ".submodules \`$2"; return; }
  (cd "$1" && find "$2" -name '*.lean' | sort) | while read -r f; do progat "$1/$f" || echo ".one \`$(echo "${f%.lean}" | tr / .)"; done | paste -sd, - | sed '/^$/d'
}
libdecl() {
  echo "lean_lib $1 where"; echo "  srcDir := \"$2\""
  local g; g=$(subglobs "$2" "$1")
  if [ -f "$2/$1.lean" ] && ! progat "$2/$1.lean"; then echo "  roots := #[\`$1]"; echo "  globs := #[${g:+$g, }.one \`$1]"
  else echo "  roots := #[]"; echo "  globs := #[$g]"; fi
  [ "$PRE" = 1 ] && echo "  precompileModules := true"
}
gen() {
  local v=$1 d=$OUT/$1; mkdir -p "$d"; echo "$TOOLCHAIN" > "$d/lean-toolchain"
  {
    echo 'import Lake'; echo 'open Lake DSL System'
    echo "package breadth$v where"
    echo '  moreLinkArgs := #["-Wl,--gc-sections"]'; echo '  enableArtifactCache := true'; echo '  restoreAllArtifacts := true'
    if [ $v = hpl ]; then
      echo "require leaner from \"$HPLDIR\""
      echo 'module_data leanerO : FilePath'
      echo 'def hplArgsOf : Lean.Name → Option (Array String)'
      for m in $(cat "$OUT/skip.txt" 2> /dev/null); do echo "  | \`$m => none"; done
      echo '  | _ => some #[]'
      echo 'module_facet leanerArgs (mod : Module) : Option (Array String) := return .pure (hplArgsOf mod.name)'
      facet='  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]'
    else facet=''; fi
    local i=0 c
    for c in "${EXTC[@]}"; do i=$((i+1))
      cat <<EOT
target cext$i pkg : FilePath := do
  let mut oFiles : Array (Job FilePath) := #[]
  for file in (← (System.FilePath.mk "$c").readDir) do
    if file.path.extension == some "c" then
      let obj := pkg.buildDir / "cext$i" / ((file.fileName.dropSuffix ".c" |>.copy) ++ ".o")
      let src ← inputTextFile file.path
      let weakArgs := #["-I", (← getLeanIncludeDir).toString, "-I", "$c", "-O", "-fPIC"]
      oFiles := oFiles.push <| ← buildO obj src weakArgs (extraDepTrace := getLeanTrace)
  buildStaticLib (pkg.staticLibDir / nameToStaticLib "cext$i") oFiles
extern_lib libcext$i := cext$i.fetch
EOT
    done
    for l in $libs; do
      libdecl "$l" "$PKG"
      [ -n "$facet" ] && echo "$facet"
    done
    echo "$deplibs" | while IFS=$'\t' read -r l base; do [ -n "$l" ] || continue
      libdecl "$l" "$base"
      [ -n "$facet" ] && echo "$facet"
    done
    for t in test tests; do
      [ -d "$PKG/$t" ] && [ -n "$(find "$PKG/$t" -name '*.lean' -print -quit)" ] || continue
      echo "lean_lib breadthtest_$t where"; echo "  srcDir := \"$PKG/$t\""
      echo "  roots := #[$(cd "$PKG/$t" && for f in *.lean; do [ -f "$f" ] && ! echo "$progs" | grep -qx "$t/$f" && echo "\`${f%.lean}"; done | paste -sd, -)]"
      echo "  globs := #[$( (cd "$PKG/$t" && for f in *.lean; do [ -f "$f" ] && ! echo "$progs" | grep -qx "$t/$f" && echo ".one \`${f%.lean}"; done; for d in */; do [ -n "$(find "$d" -name '*.lean' -print -quit 2> /dev/null)" ] && subglobs "$PKG/$t" "${d%/}"; done) | paste -sd, -)]"
      [ -n "$facet" ] && echo "$facet"
    done
    for p in $progs; do
      n=$(echo "${p%.lean}" | tr '/.' '__'); top=${p%%/*}; sd=$PKG; rel=${p%.lean}
      case $top in test|tests) if [ "$p" != "$top" ] && [ "$top/" != "$p" ]; then sd=$PKG/$top; rel=${rel#$top/}; fi;; esac
      echo "lean_exe $n where"; echo "  srcDir := \"$sd\""; echo "  root := \`$(echo "$rel" | tr / .)"; echo "  supportInterpreter := true"
      [ -n "$facet" ] && echo "$facet"
    done
    if [ -n "$DRIVER" ]; then
      echo "lean_exe elabdriver where"; echo "  srcDir := \"$OUT/driver\""; echo "  root := \`ElabDriver"; echo "  supportInterpreter := true"
      [ -n "$facet" ] && echo "$facet"
    fi
    [ -f "$BREADTH/$NAME.lake" ] && sed -e "s#@PKG@#$PKG#g" -e "s#@LIBS@#$(dirname "$PKG")/hex-libs#g" "$BREADTH/$NAME.lake"
  } > "$d/lakefile.lean"
}
mkdir -p "$OUT/driver"; [ "$BUILD" = 1 ] && : > "$OUT/skip.txt"; touch "$OUT/skip.txt"
if [ -n "$DRIVER" ]; then sed "s/@IMPORT@/$DRIVER/" "$BREADTH/ElabDriver.lean" > "$OUT/driver/ElabDriver.lean"; fi
gen lean; gen hpl
echo "breadth: $NAME libs=[$(echo $libs)] programs=[$(echo $progs)]" >&2

[ -f "$BREADTH/$NAME.setup" ] && . "$BREADTH/$NAME.setup"
exes=$(for p in $progs; do echo "${p%.lean}" | tr '/.' '__'; done)
[ -n "$DRIVER" ] && exes="$exes elabdriver"
( while sleep 10; do ps -eo pid=,etimes=,args= | awk -v out="$OUT/" -v lim="${BREADTH_MODULE_TIMEOUT:-900}" \
    'index($0, "bin/leaner ") && index($0, out) && $2 > lim { print $1 }' | xargs -r kill; done ) &
WATCHDOG=$!; trap 'kill $WATCHDOG 2> /dev/null' EXIT
if [ "$BUILD" = 1 ]; then
  tlibs=$(for t in test tests; do grep -q "^lean_lib breadthtest_$t " "$OUT/lean/lakefile.lean" && echo "breadthtest_$t"; done)
  libt=$(for l in $libs $(echo "$deplibs" | cut -f1) $tlibs; do echo "$l"; done)
  (cd "$OUT/lean" && T lake build $libt > "$OUT/build-lean.log" 2>&1; T lake build $exes >> "$OUT/build-lean.log" 2>&1; echo "lean build exit $?" >> "$OUT/build-lean.log")
  for f in "$OUT"/build-hpl[0-9]*.log; do [ -f "$f" ] && : > "$f"; done
  (cd "$OUT/hpl" && T lake build $(for l in $libs $(echo "$deplibs" | cut -f1) $tlibs; do echo "$l:static"; done) > "$OUT/build-hpl.log" 2>&1; T lake build $exes >> "$OUT/build-hpl.log" 2>&1; echo "hpl build exit $?" >> "$OUT/build-hpl.log")
  pass=1
  while [ $pass -lt 4 ]; do
    grep -ohE '^✖ .*[ /][A-Za-z0-9_.]+:leanerC' "$OUT"/build-hpl*.log | sed -E 's/.*[ /]([A-Za-z0-9_.]+):leanerC/\1/' | sort -u > "$OUT/skip.new"
    cmp -s "$OUT/skip.new" "$OUT/skip.txt" && break
    mv "$OUT/skip.new" "$OUT/skip.txt"; pass=$((pass + 1)); gen hpl
    (cd "$OUT/hpl" && T lake build $(for l in $libs $(echo "$deplibs" | cut -f1) $tlibs; do echo "$l:static"; done) > "$OUT/build-hpl$pass.log" 2>&1
      T lake build $exes >> "$OUT/build-hpl$pass.log" 2>&1; echo "hpl build (failed modules by Lean) exit $?" >> "$OUT/build-hpl$pass.log")
  done
fi

R=$OUT/results.tsv; : > "$R"
IR=$OUT/hpl/.lake/build/ir/hpl
{ for l in $libs; do printf '%s\t%s\n' "$l" "$PKG"; done; echo "$deplibs"; } | while IFS=$'\t' read -r l base; do [ -n "$l" ] || continue
  for f in $(cd "$base" && find "$l.lean" "$l" -name '*.lean' 2> /dev/null | sort); do
    m=$(echo "${f%.lean}" | tr / .)
    meta=plain
    grep -qE '^\s*(elab|macro|syntax|initialize|declare_syntax_cat|elab_rules|macro_rules|@\[(command_elab|tactic|term_elab|builtin_|simproc))|^import Lean\.(Elab|Meta)' "$base/$f" && meta=meta
    case $m in *.Tactic.*|*.Linter.*|*Linter|*.Tactic) meta=meta;; esac
    if [ -f "$IR/$m.c" ]; then st=compiled; why=-
    else
      if grep -qhE "^✖ .*[ /]$m:leanerC" "$OUT"/build-hpl*.log && [ ! -f "$OUT/lean/.lake/build/lib/lean/$(echo "$m" | tr . /).olean" ]; then st=failed-in-lean-too
        why=$(grep -A4 -E "^✖ \[[0-9/]*\] (Building|Running) $m( |$)" "$OUT/build-lean.log" | grep -m1 -E '^error' | cut -c1-160 | tr '\t' ' '); why=${why:--}
      elif grep -qhE "^✖ .*[ /]$m:leanerC" "$OUT"/build-hpl*.log; then st=failed
        why=$(grep -hA4 -E "^✖ .*[ /]$m:leanerC" "$OUT"/build-hpl*.log | grep -m1 -E '^error|error\[' | sed -E 's#^.*(error\[)#\1#' | cut -c1-160 | tr '\t' ' '); why=${why:--}
        case $why in *"code 143"*) why="$why (the watchdog's kill: over BREADTH_MODULE_TIMEOUT=${BREADTH_MODULE_TIMEOUT:-900}s)";; *"code 137"*) why="$why (killed at the memory limit)";; esac
      else st=blocked; why="an import failed"; fi
    fi
    printf 'module\t%s\t%s\t%s\t%s\n' "$m" "$meta" "$st" "$why" >> "$R"
  done
done
run_both() {
  local kind=$1 name=$2; shift 2
  local d=$OUT/diffs/$kind.$(echo "$name" | tr / _); mkdir -p "$d"
  if [ "$kind" = program ] && [ "$1" != sh ] && { [ ! -x "${1/@V@/lean}" ] || [ ! -x "${1/@V@/hpl}" ]; }; then
    printf '%s\t%s\tskipped\tnot built: lean=%s hpl=%s\n' "$kind" "$name" "$([ -x "${1/@V@/lean}" ] && echo yes || echo no)" "$([ -x "${1/@V@/hpl}" ] && echo yes || echo no)" >> "$R"; return; fi
  for v in lean hpl; do
    t0=$(date +%s%N)
    (cd "$OUT/$v" && LEAN_PATH="$OUT/$v/.lake/build/lib/lean" T "${@/@V@/$v}" > "$d/$v.out" 2> "$d/$v.err" < /dev/null; echo $? > "$d/$v.rc")
    eval "ms_$v=$(( ($(date +%s%N) - t0) / 1000000 ))"
  done
  for v in lean hpl; do for e in out err; do sed "s#$OUT/$v\b#<PROJ>#g" "$d/$v.$e" > "$d/$v.$e.norm"; done; done
  local wall="wall_ms lean=$ms_lean hpl=$ms_hpl"; [ "$(cat "$d/lean.rc")" = 124 ] && wall="$wall (lean timed out)"; [ "$(cat "$d/hpl.rc")" = 124 ] && wall="$wall (hpl timed out)"
  if cmp -s "$d/lean.out.norm" "$d/hpl.out.norm" && cmp -s "$d/lean.err.norm" "$d/hpl.err.norm" && cmp -s "$d/lean.rc" "$d/hpl.rc"; then
    printf '%s\t%s\tequal\trc=%s stdout=%sB stderr=%sB %s\n' "$kind" "$name" "$(cat "$d/lean.rc")" "$(wc -c < "$d/lean.out")" "$(wc -c < "$d/lean.err")" "$wall" >> "$R"
  else printf '%s\t%s\tdifferent\trc=%s/%s %s\n' "$kind" "$name" "$(cat "$d/lean.rc")" "$(cat "$d/hpl.rc")" \
    "$(cmp -s "$d/lean.out.norm" "$d/hpl.out.norm" || echo -n 'stdout ')$(cmp -s "$d/lean.err.norm" "$d/hpl.err.norm" || echo -n 'stderr ')$wall" >> "$R"; fi
}
if [ "$ONLY" != lib ]; then
  ARGS=$BREADTH/$NAME.args
  for p in $progs; do
    n=$(echo "${p%.lean}" | tr '/.' '__')
    if [ -f "$ARGS" ] && grep -q "^$n	" "$ARGS"; then
      grep "^$n	" "$ARGS" | cut -f2- | while IFS= read -r a; do
        full=${a//@PKG@/$PKG}; full=${full//@BREADTH@/$BREADTH}; full=${full//@EXE@/$OUT/@V@/.lake/build/bin/$n}; if [[ $a =~ @MODULES:([A-Za-z0-9_.]+)@ ]]; then
          full=${a//@MODULES:${BASH_REMATCH[1]}@/$(awk -F'\t' -v p="${BASH_REMATCH[1]}." '$1=="module" && index($2, p)==1 {print $2}' "$R" | tr '\n' ' ')}; fi
        if [ "${a:0:1}" = '!' ]; then
          run_both program "$n ${a:0:70}" sh -c "${full:1}" _ ; else
        run_both program "$n ${a:0:70}" "$OUT/@V@/.lake/build/bin/$n" $full; fi
      done
    else run_both program "$n" "$OUT/@V@/.lake/build/bin/$n"; fi
  done
  if [ -n "$DRIVER" ]; then
    for t in $(cd "$PKG" && find . -path ./.lake -prune -o -type f -name '*.lean' -print | grep -iE '^\./[^/]*test[^/]*/' | sed 's#^\./##' | sort); do
      run_both test "$t" "$OUT/@V@/.lake/build/bin/elabdriver" "$PKG/$t"
    done
  fi
fi
sort -o "$R" "$R"
{ awk -F'\t' '$1=="module"{split($2,c,"."); t[c[1]]++; k[c[1]" "$3" "$4]++} END{for(x in t) print "summary\t" x " modules total\t" t[x]; for(x in k) print "summary\t" x "\t" k[x]}' "$R"
  awk -F'\t' '$1=="program"||$1=="test"{c[$1" "$3]++} END{for(x in c) print "summary\t" x "\t" c[x]}' "$R"; } | sort > "$OUT/summary.tsv"
cat "$OUT/summary.tsv"
echo "breadth: records in $OUT/results.tsv, differing outputs in $OUT/diffs/, logs $OUT/build-{lean,hpl}.log" >&2
