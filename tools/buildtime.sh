# tools/buildtime.sh (sourced by run.sh): buildtime LANG BUILD SRCDIR sets BT to the five build columns of one record,
#   "build_ms build_cpu_ms build_rss_kb rebuild_ms build_stages" (NA where there is none; rec prints BT and resets it).
# Clean build: BUILD_RUNS (5) times, each in an empty build/bt/ holding a copy of the source directory, the build's commands of
#   run.sh one stage at a time under build/measure. build_ms and build_cpu_ms: the median over the runs of the sum over the
#   stages (wall; user+sys of the stage's whole process tree). build_rss_kb: the largest peak resident set of one process of
#   the tree, over all stages and runs (wait4's ru_maxrss; processes running side by side, as dotnet's and go's, are not summed).
# Rebuild (rebuild_ms; go, cs, haskell): after each clean build the source's constant `lbRebuild = 0` (appended to the copy before
#   the clean build) is changed and the same commands run again in the same directory, with whatever the toolchain kept.
#   NA for c and rust (one rustc call; cargo's release profile has incremental compilation off) and for lean and hpl (one module:
#   lake would rerun lean and leanc on it), where a rebuild is the build.
# Not timed, done before each clean build: dotnet restore (NuGet); Go's standard library packages (the Go cache is primed by a
#   build of the unchanged source, so the timed build finds its imports compiled, and compiles and links the program);
#   tools/annot_stub.c for lean and hpl. Kept in the times: process start-up of every tool. dotnet runs with
#   --disable-build-servers (a compiler server that outlives the build is not in the process tree), so it is slower than in an editor.
# build_stages: `stage=ms;...`, the median wall time of each stage (for hpl and lean: the compiler, clang (leanc -c), link), then
#   hpl.<phase>=ms, the median of each line of `leaner -Z timings` over the timed runs (frontend is Lean's elaboration of the module
#   inside hpl), and lean.compile, lean.emitc, lean.import: sums of the profiler's cumulative times of one more run of lean
#   that is not timed (-Dprofiler=true).
bt_run() { # bt_run KIND RUN: every stage of S in $D, one line each in $D.raw; 1 when a stage fails ($D.log has its output)
  local s m wall_ms wall_min_ms cpu_ms rss_kb
  for s in "${S[@]}"; do
    m=$(cd "$D" && "$B/measure" 1 bash -c "{ ${s#*|}; } > $D.log 2>&1") || { echo "run.sh: build time of $l $name: stage ${s%%|*} failed, see ${D#$ROOT/}.log" >&2; return 1; }
    eval "$m"; echo "$1 $2 ${s%%|*} $wall_ms $cpu_ms $rss_kb" >> "$D.raw"
  done
}
buildtime() {
  local l=$1 name=$2 src=$ROOT/$3 D=$B/bt S=() edit="" i
  local pre=""; [[ $l == hpl ]] && { . "$ROOT/tools/leaner-link.sh"; leaner_toolchain || return; pre="PATH=$LEANER_TC/bin:\$PATH LEAN_CC=$LEANER_TC/bin/leaner-cc "; }
  local cc="clang|${pre}leanc -O3 -DNDEBUG -c x.c -o x.o" ld="link|leanc x.o stub.o -o out"; [[ $l == hpl ]] && ld="link|{ ${pre}leanc x.o -o out || ${pre}leanc x.o stub.o -o out; }"
  local rtf=""; case $name in *-rt-mi) rtf="--runtime leaner --allocator mimalloc" ;; *-rt-hpl) rtf="--runtime leaner --allocator leaner" ;; esac
  local hpl="LEAN_PATH=$LEANER_LEAN_PATH $HPL src/Main.lean -o x.c $rtf" lean="cd src && LEAN_PATH=$LEANER_LEAN_PATH lean"
  BT=$NA5
  case $l-$name in
    c-*) S=("clang|clang -$name src/main.c -o out -lm") ;;
    rust-*) S=("rustc|rustc --edition 2021 -C opt-level=3 src/main.rs -o out") ;;
    go-*) S=("go|cd src && GO111MODULE=off GOCACHE=$D/gocache go build -o ../out main.go"); edit='main.go|const lbRebuild = 0'
      (cd "$src" && GO111MODULE=off GOCACHE=$B/gocache-deps go build -o /dev/null main.go) ;;
    haskell-*) S=("ghc|ghc -O2 -rtsopts -outputdir hs.o -o out src/Main.hs"); edit='Main.hs|lbRebuild :: Int\nlbRebuild = 0' ;;
    cs-jit) S=("dotnet|dotnet build p/p.csproj -c Release -o out --no-restore --disable-build-servers") ;;&
    cs-aot) S=("dotnet|dotnet publish p/p.csproj -c Release -o out --no-restore --disable-build-servers") ;;&
    cs-jit|cs-aot) edit='Main.cs|class LbRebuild { public const int lbRebuild = 0; }' ;;
    lean-*) S=("lean|$lean -c ../x.c Main.lean" "$cc" "$ld") ;;
    hpl-*) S=("hpl|$hpl -Z timings 2>> $D.timings" "$cc" "$ld") ;;
    *) return ;;
  esac
  : > "$D.raw"; : > "$D.prof"; : > "$D.timings"
  for i in $(seq "$BUILD_RUNS"); do
    rm -rf "$D"; mkdir -p "$D"; cp -rL "$src" "$D/src"
    [ -z "$edit" ] || printf "${edit#*|}\n" >> "$D/src/${edit%%|*}"
    case $l-$name in
      go-*) cp -r "$B/gocache-deps" "$D/gocache" ;;
      cs-jit) csproj "$D/p" "$D/src/Main.cs" "" "" ;;&
      cs-aot) csproj "$D/p" "$D/src/Main.cs" "<PublishAot>true</PublishAot><RuntimeIdentifier>linux-x64</RuntimeIdentifier>" "" ;;&
      cs-*) dotnet restore "$D/p/p.csproj" > "$D.log" 2>&1 || { echo "run.sh: build time of cs $name: dotnet restore failed, see ${D#$ROOT/}.log" >&2; return; } ;;
      lean-*|hpl-*) leanc -c "$ROOT/tools/annot_stub.c" -o "$D/stub.o" ;;
    esac
    bt_run build "$i" || return
    [ -z "$edit" ] || { sed -i "s/lbRebuild = 0/lbRebuild = $i/" "$D/src/${edit%%|*}"; bt_run rebuild "$i" || return; }
  done
  case $l in
    hpl) sed -n 's/^time\t\(.*\)\t\(.*\)/detail 0 hpl.\1 \2 0 0/p' "$D.timings" >> "$D.raw" ;;
    lean) (eval "cd $D/src && LEAN_PATH=$LEANER_LEAN_PATH lean -Dprofiler=true -Dprofiler.threshold=100000 -c ../x.c Main.lean" > "$D.prof" 2>&1) ;;
  esac
  BT=$(python3 "$ROOT/tools/buildtime.py" "$D.raw" "$D.prof")
}
