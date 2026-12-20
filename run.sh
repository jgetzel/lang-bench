#!/usr/bin/env bash
# lang-bench driver: builds and measures <program>/<language>/ sources. One TSV record per (program, language, build) on stdout
# and in results/<date>-<host>.tsv; the compilers' versions, flags and the machine's load go to results/<date>-<host>.meta.tsv.
# usage: ./run.sh [--json] [--label=host|cpu] [--alloc] [--rt] [--build-only | --build-time] [program...] [language...]     (none named: all of them)
#   languages: hpl lean c rust go cs haskell      builds: hpl, lean, O2 O3 (c), release (rust), go, jit jit-warm aot (cs), O2 (haskell)
#   env: HPL=<path to the hpl binary> (default ~/workspace/high-perf-lean/.lake/build/bin/leaner)
#        LEANER_LEAN_PATH=<directory of Leaner.Annot's .olean files> (default: .lake/build/lib/lean of the repository the binary is in)
#        LB_WAIT_LOAD=<n>: before the first timed run wait until the 1-minute load is under n (LB_WAIT_MAX=300 seconds at most, then exit 3)
#        HPL_COMMIT=<what to record as hpl's version when the binary is not in a git checkout>
#   --rt: also hpl-rt-mi and hpl-rt-hpl rows: leaner --runtime leaner --allocator mimalloc | hpl (allocs NA: no Lean allocator to count).
#   --nonative: also hpl-nonative rows (leaner -Z disable=native,namerules), the same sources (#1296, #1297: -Z disable=native,namerules costs nothing?).
#   hpl rows: before the first build tools/hpl-probe.sh compiles a program that imports Leaner.Annot with HPL and LEANER_LEAN_PATH and exits 3 on an error or an abi.mismatch record
#        (a stale hpl-ship, #1317); tools/ship-hpl.sh refreshes hpl-ship from a built checkout.
#   --mi: only the c O2-mi/O3-mi and rust mi rows of --alloc (Lean's mimalloc linked statically).
#   --alloc: more builds of the same sources, beside the default ones: c O3-mimalloc, O3-jemalloc and rust mimalloc, jemalloc
#        (malloc and free replaced at link time by the shared library; the build fails if the allocator is not the one running),
#        hpl-noreuse (leaner -Z disable=reuse: no constructor reset/reuse; Lean's allocator as in hpl).
#   A spec's stack_kb= is the stack limit (ulimit -s) for that program's runs; 8192 for the others.
#   --build-time: measures the builds, not the programs: the record's build columns are filled and its run columns are NA
#        (a run of its own, so that the builds' load is not in the programs' times). BUILD_RUNS=5 (clean builds, and rebuilds, per build).
#        RUNS=5 (timed runs per build)   LB_MEM_MAX=12G (cgroup memory limit for everything; "off" for none)   CPUS=<taskset list> (default: not pinned)
# Toolchains: nix develop -c ./run.sh      (first use downloads them; C# also restores NuGet packages: reads from the network, sends nothing)
# Columns: wall_ms (median of RUNS), wall_min_ms, cpu_ms (user+sys, all threads), instructions_u and the other counters (user space,
#   all threads; tools/hwc.sh says what each event is: l2_miss is perf's cache-misses, mem_fills the fills from DRAM on Zen 3 or
#   LLC-load-misses), *_mpki per 1000 instructions, hw_pct under 100 means perf multiplexed, peak_rss_kb, bin_bytes (cs jit: the
#   .dll without the shared runtime; bin_bytes_stripped: the same file after `strip`, NA where strip refuses it), startup_ms (median wall with the spec's start= argument), allocs (hpl, lean: allocations
#   asked for by the compiled code; c, rust: malloc+calloc+realloc calls), alloc_bytes (haskell: the RTS's bytes allocated),
#   sloc (non-blank, non-comment-only lines of the language's directory), load (the mean number of runnable tasks other than the program and the sampler
#   while the row's timed and start-up runs went: /proc/loadavg's running count every 0.4 s; 0 on an idle machine. The 1-minute load average counted the run's own builds).
#   load in a --build-time record: the mean number of cores busy with work that is not this run's while the record's builds were timed
#   (/proc/stat less the run's cgroup); a record at 1.5 or more is timed again after a minute, BUILD_TRIES=3 times at most, and keeps its last load.
#   sys_ms (median system time of the runs), minor_faults (median), major_faults (largest): the last three columns.
#   build_ms, build_cpu_ms, build_rss_kb, rebuild_ms, build_stages: --build-time gives the median of BUILD_RUNS (5) builds; an ordinary run fills them too, from LB_ROW_BUILDS (default 1)
#     clean builds of the row's own build, timed before its runs (LB_ROW_BUILDS=0: NA as before; one sample: use --build-time for medians). tools/buildtime.sh says what is and is not in them.
# A build or a run that fails is a record with ok=FAIL and the reason in note; the exit status is 1 if any record failed.
if [ -z "${LB_MEMCAP:-}" ] && [ "${LB_MEM_MAX:-12G}" != off ] && systemd-run --user --scope -q true 2>/dev/null; then
  LB_MEMCAP=${LB_MEM_MAX:-12G} exec systemd-run --user --scope -q -p MemoryMax="${LB_MEM_MAX:-12G}" -p MemorySwapMax=0 -p OOMPolicy=continue -- bash "$0" "$@"
fi
set -uo pipefail
cd "$(dirname "$0")"; ROOT=$PWD
LANGS="hpl lean c rust go cs haskell"
json=0; build_only=0; build_time=0; alloc=0; nonative=0; mi=0; rt=0; progs=(); langs=()
for a in "$@"; do
  if [ "$a" = --json ]; then json=1
  elif [[ $a == --label=* ]]; then export LB_LABEL=${a#--label=}
  elif [ "$a" = --alloc ]; then alloc=1; mi=1
  elif [ "$a" = --mi ]; then mi=1
  elif [ "$a" = --nonative ]; then nonative=1
  elif [ "$a" = --rt ]; then rt=1
  elif [ "$a" = --build-only ]; then build_only=1
  elif [ "$a" = --build-time ]; then build_time=1
  elif [ -f "$a/spec" ]; then progs+=("${a%/}")
  elif [[ " $LANGS " == *" $a "* ]]; then langs+=("$a")
  else echo "run.sh: '$a' is neither a program (a directory with a spec file) nor a language ($LANGS)" >&2; exit 2; fi
done
[ ${#progs[@]} -gt 0 ] || progs=($(ls -d */spec | xargs -n1 dirname))
[ ${#langs[@]} -gt 0 ] || langs=($LANGS)
RUNS=${RUNS:-5}; BUILD_RUNS=${BUILD_RUNS:-5}
HPL=${HPL:-$HOME/workspace/high-perf-lean/.lake/build/bin/leaner}
HPL_ROOT=${HPL_ROOT:-$(cd "$(dirname "$HPL")/../../.." 2>/dev/null && pwd)}
[ ! -f "$(dirname "$HPL")/../tools/cc/leanc" ] || HPL_ROOT=$(cd "$(dirname "$HPL")/.." && pwd)   # hpl-ship carries the tools (tools/ship-hpl.sh)
LEANER_LEAN_PATH=${LEANER_LEAN_PATH:-$HPL_ROOT/.lake/build/lib/lean}   # the Leaner.Annot library, for sources that import it
export LEAN_CC=$ROOT/tools/clang-cc   # Lean's bundled clang for both Lean builds; the Nix leanc would take gcc
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
B=$ROOT/build; mkdir -p "$B" results
label=$("$ROOT/tools/label.sh") || exit 2
stamp=$(date +%F-%H%M)-$label; OUT=$ROOT/results/$stamp.tsv; META=$ROOT/results/$stamp.meta.tsv
[ "$B/measure" -nt tools/measure.c ] || clang -O2 tools/measure.c -o "$B/measure"
PIN=(); [ -z "${CPUS:-}" ] || PIN=(taskset -c "$CPUS")

meta() { printf '%s\t%s\n' "$1" "$2" >> "$META"; }
: > "$META"
meta date "$(date -Is)"; meta host "$label"; meta cpu "$(sed -n 's/^model name\t: //p' /proc/cpuinfo | head -1)"
if [[ " ${langs[*]} " == *" hpl "* ]]; then HPL=$HPL LEANER_LEAN_PATH=$LEANER_LEAN_PATH tools/hpl-probe.sh || exit 3; fi
meta load_start "$(cut -d' ' -f1-3 /proc/loadavg)"; meta runs "$RUNS"; meta pinned "${CPUS:-no}"; meta mem_limit "${LB_MEMCAP:-none}"
meta quiet_at_start "$(awk '{print ($1 < 1.5) ? "yes" : ($1 < 2) ? "times only: load is 1.5 or more, the cache counts are not to be reported" : "no: load is 2 or more, neither times nor cache counts are to be reported"}' /proc/loadavg)"
meta version_lean "$(lean --version 2>&1)"; meta version_leanc_clang "$("$(dirname "$(dirname "$(elan which lean)")")/bin/clang" --version | head -1)"
meta version_hpl "$([ -x "$HPL" ] && echo "$HPL at ${HPL_COMMIT:-$(git -C "$HPL_ROOT" rev-parse --short HEAD 2>/dev/null || echo 'no git checkout')}, binary sha256 $(sha256sum "$HPL" | cut -c1-12)" || echo "not found at $HPL")"
meta version_clang "$(clang --version | head -1)"; meta version_rustc "$(rustc --version)"; meta version_go "$(go version)"
meta version_dotnet "$(dotnet --version)"; meta version_ghc "$(ghc --numeric-version)"; meta version_perf "$(perf --version)"; meta hw_mem_fills_event "${HWC_LLC:-none on this CPU}"; meta nmi_watchdog "$(cat /proc/sys/kernel/nmi_watchdog)"
meta flags_lean "lean -c; leanc -O3 -DNDEBUG (what lake's release build passes)"; meta flags_hpl "hpl (the whole module; every hpl row, also hpl-noreuse: -Z disable=reuse); then as lean"
meta flags_c "clang -O2 | -O3, -lm"; meta flags_rust "rustc --edition 2021 -C opt-level=3 (cargo's release profile)"; meta flags_go "go build"
meta flags_cs "net10.0 Release, InvariantGlobalization, ImplicitUsings (the Benchmarks Game entries need it); jit: dotnet build, TieredPGO default; aot: PublishAot"; meta flags_haskell "ghc -O2 -rtsopts"

HEAD="date program group language build args ok wall_ms wall_min_ms cpu_ms instructions_u peak_rss_kb bin_bytes startup_ms allocs alloc_bytes sloc cycles_u ipc l1d_miss l2_miss mem_fills branch_miss l1d_mpki l2_mpki mem_mpki branch_mpki hw_pct load note build_ms build_cpu_ms build_rss_kb rebuild_ms build_stages sys_ms minor_faults major_faults bin_bytes_stripped"
echo "$HEAD" | tr ' ' '\t' | tee "$OUT"
fail=0
NA5="NA NA NA NA NA"; NA11="$NA5 $NA5 NA"; NA12="$NA11 NA"; BT=$NA5; XT="NA NA NA"; ST=NA; waited=0
. tools/hwc.sh
. tools/buildtime.sh

sloc() { cat "$@" 2>/dev/null | grep -vcE '^\s*($|//|--|/\*|\*/|#!)'; }
# build_<lang> PROGRAM SRCDIR TAG: fills BUILDS with "build|binary for the size|allocs mode|command..." entries, or sets ERR.
lean_c() { # lean_c SRC OUTBASE BACKEND [HPL-FLAGS]
  local src=$1 o=$2 be=$3
  if [ "$be" = hpl ]; then
    [ -x "$HPL" ] || { ERR="hpl binary not found at $HPL (set HPL=)"; return 1; }
    LEAN_PATH=$LEANER_LEAN_PATH "$HPL" "$src" -o "$o.c" ${4:-} > "$o.log" 2>&1 || { ERR="hpl: $(grep -m1 -i error "$o.log" | cut -c1-200)"; return 1; }
  else
    (cd "$(dirname "$src")" && LEAN_PATH=$LEANER_LEAN_PATH lean -c "$o.c" "$(basename "$src")") > "$o.log" 2>&1 || { ERR="lean: $(grep -m1 error "$o.log" | cut -c1-200)"; return 1; }
  fi
  # hpl rows build the way a release build does (#1350): the toolchain hpl's lakefile resolves (lake query leanercc: clang, Lean's runtime as ThinLTO bitcode, release link flags);
  # lean rows keep plain leanc. The subshell keeps its PATH and LEAN_CC away from every other row.
  if [ "$be" = hpl ]; then
    ( G=$(cd "$HPL_ROOT" && lake query leanercc) || exit 1; export PATH=$G/bin:$PATH LEAN_CC=$G/bin/leaner-cc
      leanc -c "$ROOT/tools/annot_stub.c" -o "$o.stub.o" 2>> "$o.log" || { ERR="tools/annot_stub.c did not compile"; return 1; }  # for sources that import Leaner.Annot
      leanc -O3 -DNDEBUG -c "$o.c" -o "$o.o" >> "$o.log" 2>&1 && leanc "$o.o" "$o.stub.o" -o "$o" >> "$o.log" 2>&1 || { ERR="leanc: $(grep -m1 error "$o.log" | cut -c1-200)"; return 1; }
      case "${4:-}" in *"--runtime leaner"*) exit 0 ;; esac
      [ -f "$B/lean_count.o" ] || leanc -O2 -c tools/lean_count.c -o "$B/lean_count.o"
      leanc "$o.o" "$o.stub.o" "$B/lean_count.o" -Wl,--wrap=lean_alloc_object -Wl,--wrap=lean_alloc_small_object_core -o "$o-count" >> "$o.log" 2>&1
    ) || return 1
  else
    leanc -c "$ROOT/tools/annot_stub.c" -o "$o.stub.o" 2>> "$o.log" || { ERR="tools/annot_stub.c did not compile"; return 1; }  # for sources that import Leaner.Annot
    leanc -O3 -DNDEBUG -c "$o.c" -o "$o.o" >> "$o.log" 2>&1 && leanc "$o.o" "$o.stub.o" -o "$o" >> "$o.log" 2>&1 || { ERR="leanc: $(grep -m1 error "$o.log" | cut -c1-200)"; return 1; }
    [ -f "$B/lean_count.o" ] || leanc -O2 -c tools/lean_count.c -o "$B/lean_count.o"
    leanc "$o.o" "$o.stub.o" "$B/lean_count.o" -Wl,--wrap=lean_alloc_object -Wl,--wrap=lean_alloc_small_object_core -o "$o-count" >> "$o.log" 2>&1
  fi
}
build_lean() { NOTE=""; lean_c "$ROOT/$2/Main.lean" "$B/$1/lean$3" lean && BUILDS=("lean$3|$B/$1/lean$3|stderr:$B/$1/lean$3-count|$B/$1/lean$3"); }
build_hpl()  {
  NOTE=""; lean_c "$ROOT/$2/Main.lean" "$B/$1/hpl$3" hpl && BUILDS=("hpl$3|$B/$1/hpl$3|stderr:$B/$1/hpl$3-count|$B/$1/hpl$3") || return 1
  [ $nonative = 0 ] || { lean_c "$ROOT/$2/Main.lean" "$B/$1/hpl$3-nonative" hpl "-Z disable=native,namerules" && BUILDS+=("hpl$3-nonative|$B/$1/hpl$3-nonative|stderr:$B/$1/hpl$3-nonative-count|$B/$1/hpl$3-nonative"); }
  [ $rt = 0 ] || { local ra
    for ra in mi:mimalloc hpl:hpl; do
      lean_c "$ROOT/$2/Main.lean" "$B/$1/hpl$3-rt-${ra%%:*}" hpl "--runtime leaner --allocator ${ra#*:}" || { RTREC+=("hpl$3-rt-${ra%%:*}|$(grep '^leaner: ' "$B/$1/hpl$3-rt-${ra%%:*}.log" | tail -1 | cut -c1-300)"); ERR=""; continue; }
      BUILDS+=("hpl$3-rt-${ra%%:*}|$B/$1/hpl$3-rt-${ra%%:*}|none|$B/$1/hpl$3-rt-${ra%%:*}")
    done; }
  [ $alloc = 0 ] || { lean_c "$ROOT/$2/Main.lean" "$B/$1/hpl$3-noreuse" hpl "-Z disable=reuse" && BUILDS+=("hpl$3-noreuse|$B/$1/hpl$3-noreuse|stderr:$B/$1/hpl$3-noreuse-count|$B/$1/hpl$3-noreuse"); }
}
# with_alloc PROGRAM OUT COMPILE...: for mimalloc and jemalloc, runs COMPILE -o OUT-<allocator> with the library put before libc,
# and checks at the start size that the loader binds malloc to that library (else the build fails: malloc is still glibc's).
with_alloc() {
  local p=$1 o=$2 a; shift 2
  for a in mimalloc jemalloc; do
    "$@" -o "$o-$a" > "$o-$a.log" 2>&1 || { ERR="$a: $(grep -m1 error "$o-$a.log" | cut -c1-200)"; return 1; }
    (cd "$p" && LD_DEBUG=bindings "$o-$a" $start 2>&1 >/dev/null) | grep -cE "binding file .* to [^ ]*/lib$a\.so[^ ]* \[0\]: normal symbol .malloc'" > /dev/null \
      || { ERR="$o-$a does not run $a: no malloc is bound to lib$a.so (LD_DEBUG=bindings $o-$a $start)"; return 1; }
  done
}
mi_lean() { [ -f "$B/mi/mimalloc.o" ] && return 0; MI_REC=$(tools/mimalloc-lean.sh "$B/mi") || { ERR="tools/mimalloc-lean.sh failed"; return 1; }; }
build_c() {
  [ -f "$B/malloc_count.so" ] || clang -O2 -shared -fPIC tools/malloc_count.c -o "$B/malloc_count.so" -ldl
  BUILDS=()
  for o in O2 O3; do
    clang -$o "$2/main.c" -o "$B/$1/c-$o" -lm > "$B/$1/c-$o.log" 2>&1 || { ERR="clang: $(grep -m1 error "$B/$1/c-$o.log" | cut -c1-200)"; return 1; }
    BUILDS+=("$o|$B/$1/c-$o|preload|$B/$1/c-$o")
  done
  [ $mi = 0 ] || { mi_lean || return 1
    for o in O2 O3; do   # Lean's mimalloc linked in statically (tools/mimalloc-lean.sh): the same C sources, malloc and free are mimalloc's
      clang -$o "$2/main.c" "$B/mi/mimalloc.o" -o "$B/$1/c-$o-mi" -lm -lpthread > "$B/$1/c-$o-mi.log" 2>&1 || { ERR="clang -$o-mi: $(grep -m1 error "$B/$1/c-$o-mi.log" | cut -c1-200)"; return 1; }
      [ "$(nm "$B/$1/c-$o-mi" | grep -c ' T mi_malloc$')" = 1 ] || { ERR="c-$o-mi has no mimalloc"; return 1; }
      BUILDS+=("$o-mi|$B/$1/c-$o-mi|none|$B/$1/c-$o-mi")
    done; }
  [ $alloc = 0 ] || { with_alloc "$1" "$B/$1/c-O3" eval clang -O3 "$2/main.c" -Wl,--no-as-needed '-l$a' -lm && BUILDS+=("O3-mimalloc|$B/$1/c-O3-mimalloc|preload|$B/$1/c-O3-mimalloc" "O3-jemalloc|$B/$1/c-O3-jemalloc|preload|$B/$1/c-O3-jemalloc") || return 1; }
}
build_rust() {
  [ -f "$B/malloc_count.so" ] || clang -O2 -shared -fPIC tools/malloc_count.c -o "$B/malloc_count.so" -ldl
  rustc --edition 2021 -C opt-level=3 "$2/main.rs" -o "$B/$1/rust" > "$B/$1/rust.log" 2>&1 || { ERR="rustc: $(grep -m1 '^error' "$B/$1/rust.log" | cut -c1-200)"; return 1; }
  BUILDS=("release|$B/$1/rust|preload|$B/$1/rust")
  [ $mi = 0 ] || { mi_lean || return 1
    rustc --edition 2021 -C opt-level=3 "$2/main.rs" -C link-arg="$B/mi/mimalloc.o" -o "$B/$1/rust-mi" > "$B/$1/rust-mi.log" 2>&1 || { ERR="rustc mi: $(grep -m1 '^error' "$B/$1/rust-mi.log" | cut -c1-200)"; return 1; }
    [ "$(nm "$B/$1/rust-mi" | grep -cE ' [Tt] _*mi_')" -gt 50 ] || { ERR="rust-mi has no mimalloc"; return 1; }
    BUILDS+=("mi|$B/$1/rust-mi|none|$B/$1/rust-mi"); }
  [ $alloc = 0 ] || { with_alloc "$1" "$B/$1/rust" eval LB_ALLOC='$a' rustc --edition 2021 -C opt-level=3 "$2/main.rs" -C "linker=$ROOT/tools/alloc-cc" && BUILDS+=("mimalloc|$B/$1/rust-mimalloc|preload|$B/$1/rust-mimalloc" "jemalloc|$B/$1/rust-jemalloc|preload|$B/$1/rust-jemalloc") || return 1; }
}
build_go() {
  (cd "$2" && GO111MODULE=off go build -o "$B/$1/go" main.go) > "$B/$1/go.log" 2>&1 || { ERR="go: $(grep -m1 . "$B/$1/go.log" | cut -c1-200)"; return 1; }
  BUILDS=("go|$B/$1/go|none|$B/$1/go")
}
build_haskell() {
  ghc -O2 -rtsopts -outputdir "$B/$1/hs.o" -o "$B/$1/haskell" "$2/Main.hs" > "$B/$1/haskell.log" 2>&1 || { ERR="ghc: $(grep -m1 -A2 error "$B/$1/haskell.log" | tr '\n' ' ' | cut -c1-200)"; return 1; }
  BUILDS=("O2|$B/$1/haskell|ghc|$B/$1/haskell")
}
csproj() { # csproj DIR SRC EXTRA-PROPERTIES EXTRA-ITEMS
  mkdir -p "$1"; cat > "$1/p.csproj" <<XML
<Project Sdk="Microsoft.NET.Sdk"><PropertyGroup><OutputType>Exe</OutputType><TargetFramework>net10.0</TargetFramework><AssemblyName>p</AssemblyName>
<EnableDefaultCompileItems>false</EnableDefaultCompileItems><InvariantGlobalization>true</InvariantGlobalization><Nullable>disable</Nullable><ImplicitUsings>enable</ImplicitUsings><NoWarn>CS8981;CS0649;CS0219</NoWarn>$3</PropertyGroup>
<ItemGroup><Compile Include="$2" />$4</ItemGroup></Project>
XML
}
build_cs() {
  local d=$B/$1/cs src=$ROOT/$2/Main.cs
  BUILDS=()
  csproj "$d/jit" "$src" "" ""
  dotnet build "$d/jit/p.csproj" -c Release -o "$d/jit/out" > "$d/jit.log" 2>&1 || { ERR="dotnet build: $(grep -m1 'error' "$d/jit.log" | cut -c1-200)"; return 1; }
  BUILDS+=("jit|$d/jit/out/p.dll|none|dotnet $d/jit/out/p.dll")
  csproj "$d/warm" "$src" "<StartupObject>Warm</StartupObject>" "<Compile Include=\"$ROOT/tools/Warm.cs\" />"
  dotnet build "$d/warm/p.csproj" -c Release -o "$d/warm/out" > "$d/warm.log" 2>&1 && BUILDS+=("jit-warm|$d/warm/out/p.dll|warm|dotnet $d/warm/out/p.dll")
  csproj "$d/aot" "$src" "<PublishAot>true</PublishAot><RuntimeIdentifier>linux-x64</RuntimeIdentifier>" ""
  dotnet publish "$d/aot/p.csproj" -c Release -o "$d/aot/out" > "$d/aot.log" 2>&1 && BUILDS+=("aot|$d/aot/out/p|none|$d/aot/out/p") \
    || CS_AOT_ERR="NativeAOT: $(grep -m1 'error' "$d/aot.log" | cut -c1-200)"
}

cpu_now() { # seconds: the machine's busy CPU time, this run's own (its cgroup; 0 without one, then load counts this run's builds too), the clock
  echo "$(awk '/^cpu /{print ($2+$3+$4+$7+$8)/100}' /proc/stat) $([ -n "${LB_MEMCAP:-}" ] && awk '/^usage_usec/{print $2/1e6}' "/sys/fs/cgroup$(sed -n "s/^0:://p" /proc/self/cgroup)/cpu.stat" || echo 0) $(date +%s.%N)"
}
rec() { printf '%s\t' "$(date +%F)" "$@" $BT $XT $ST | sed 's/\t$/\n/' | tee -a "$OUT"; BT=$NA5; XT="NA NA NA"; ST=NA; }   # XT: sys_ms and the page faults, set by a timed run. BT: the build columns, set by buildtime
# stripped_size FILE: bytes after `strip` (symbol tables and debug info removed), NA where strip refuses the file (cs jit's .dll)
stripped_size() { local t; t=$(mktemp); if strip -o "$t" "$1" 2>/dev/null; then stat -c %s "$t"; else echo NA; fi; rm -f "$t"; }
measure() { # measure PROGRAM GROUP LANG TAG SRCDIR
  local p=$1 g=$2 l=$3 tag=$4 src=$5 b ERR="" NOTE="" CS_AOT_ERR="" BUILDS=() RTREC=() r
  local n; n=$(sloc "$src"/*)
  mkdir -p "$B/$p"
  if ! build_$l "$p" "$src" "$tag"; then rec "$p" "$g" "$l" "$l$tag" "$args" FAIL NA NA NA NA NA NA NA NA NA "$n" $NA12 "build: ${ERR:-failed, see build/$p}"; fail=1; return; fi
  for r in "${RTREC[@]}"; do rec "$p" "$g" "$l" "${r%%|*}" "$args" REFUSED NA NA NA NA NA NA NA NA NA "$n" $NA12 "${r#*|}"; done
  [ -z "$CS_AOT_ERR" ] || { rec "$p" "$g" "$l" aot "$args" FAIL NA NA NA NA NA NA NA NA NA "$n" $NA12 "build: $CS_AOT_ERR"; fail=1; }
  [ $build_only = 0 ] || { for b in "${BUILDS[@]}"; do echo "# built $p $l ${b%%|*}" >&2; done; return; }
  for b in "${BUILDS[@]}"; do
    local name bin mode cmd; IFS='|' read -r name bin mode cmd <<<"$b"
    local size; size=$(stat -c %s "$bin"); ST=$(stripped_size "$bin")
    if [ $build_time = 1 ]; then
      [ "$mode" = warm ] && continue   # the jit build with tools/Warm.cs added
      local load try t0 t1   # load: the mean number of cores busy with other work during the timing; up to BUILD_TRIES times until it is under 1.5
      for try in $(seq "${BUILD_TRIES:-3}"); do
        [ $try = 1 ] || sleep 60
        t0=$(cpu_now); buildtime "$l" "$name" "$src"; t1=$(cpu_now)
        load=$(echo "$t0 $t1" | awk '{printf "%.2f", (($4 - $1) - ($5 - $2)) / ($6 - $3)}')
        [ "$BT" = "$NA5" ] || awk "BEGIN{exit !($load >= 1.5)}" || break
      done
      [ "$BT" != "$NA5" ] || fail=1
      rec "$p" "$g" "$l" "$name" "$args" "$([ "$BT" != "$NA5" ] && echo ok || echo FAIL)" NA NA NA NA NA "$size" NA NA NA "$n" $NA11 "$load" "$NOTE"
      continue
    fi
    pushd "$p" > /dev/null   # args may name files of the program directory
    if [ "$mode" = warm ]; then
      w=$($cmd $args 2>&1 >/dev/null | sed -n 's/^warm_ms=//p')
      rec "$p" "$g" "$l" "$name" "$args" "$([ -n "$w" ] && echo ok || echo FAIL)" "${w:-NA}" NA NA NA NA "$size" NA NA NA "$n" $NA11 "$(cut -d' ' -f1 /proc/loadavg)" "in-process: median of runs 3 to 5 of 5"
      popd > /dev/null; continue
    fi
    local got; got=$($cmd $args 2>"$B/$p/$l-$name.err" | sha256sum | cut -d' ' -f1)
    if [ "$got" != "$sha256" ]; then
      rec "$p" "$g" "$l" "$name" "$args" FAIL NA NA NA NA NA "$size" NA NA NA "$n" $NA12 "output sha256 $got is not the spec's $sha256; stderr: $(head -c 150 "$B/$p/$l-$name.err" | tr '\n\t' '  ')"
      fail=1; popd > /dev/null; continue
    fi
    local m s allocs=NA abytes=NA
    if [ -n "${LB_WAIT_LOAD:-}" ] && [ $waited = 0 ]; then   # once, after the first build: the first timed run starts on a quiet machine
      waited=1; local w0=$SECONDS
      until awk -v m="$LB_WAIT_LOAD" '{exit !($1 < m)}' /proc/loadavg; do
        [ $((SECONDS - w0)) -lt "${LB_WAIT_MAX:-300}" ] || { echo "run.sh: load $(cut -d' ' -f1 /proc/loadavg) is not under $LB_WAIT_LOAD after ${LB_WAIT_MAX:-300} s; nothing measured. Find what runs (top), then run again" >&2; exit 3; }
        sleep 5
      done
      meta load_first_row "$(cut -d' ' -f1-3 /proc/loadavg) after a wait of $((SECONDS - w0)) s for load under $LB_WAIT_LOAD"
    fi
    if [ "${LB_ROW_BUILDS:-1}" != 0 ]; then   # build_ms of the row: LB_ROW_BUILDS (1) clean builds of this build (tools/buildtime.sh); 0 leaves the build columns NA
      local keep=$BUILD_RUNS; BUILD_RUNS=${LB_ROW_BUILDS:-1}; popd > /dev/null; buildtime "$l" "$name" "$src" || BT=$NA5; pushd "$p" > /dev/null; BUILD_RUNS=$keep
    fi
    local lsf lsp; lsf=$(mktemp); ( while :; do awk -F'[ /]' '{print $4}' /proc/loadavg; sleep 0.4; done > "$lsf" ) & lsp=$!
    m=$("${PIN[@]}" "$B/measure" "$RUNS" $cmd $args) || { rec "$p" "$g" "$l" "$name" "$args" FAIL NA NA NA NA NA "$size" NA NA NA "$n" $NA12 "a timed run failed"; fail=1; popd > /dev/null; continue; }
    s=$("${PIN[@]}" "$B/measure" "$RUNS" $cmd $start | sed 's/^wall_ms=\([^ ]*\).*/\1/')
    kill "$lsp" 2>/dev/null; wait "$lsp" 2>/dev/null; local load; load=$(awk '{s+=$1; n++} END{v=(n? s/n : 2) - 2; printf "%.2f", v < 0 ? 0 : v}' "$lsf"); rm -f "$lsf"
    eval "$(hwc "${PIN[@]}" $cmd $args)"   # tools/hwc.sh: two more runs, user-space counters
    case $mode in
      stderr:*) allocs=$("${mode#stderr:}" $args 2>&1 >/dev/null | sed -n 's/^allocs=//p') ;;
      preload) allocs=$(LD_PRELOAD=$B/malloc_count.so $cmd $args 2>&1 >/dev/null | sed -n 's/^allocs=//p') ;;
      ghc) abytes=$($cmd $args +RTS -t --machine-readable 2>&1 >/dev/null | sed -n 's/.*("bytes allocated", "\([0-9]*\)").*/\1/p') ;;
    esac
    eval "$m"; XT="$sys_ms $minflt $majflt"
    rec "$p" "$g" "$l" "$name" "$args" ok "$wall_ms" "$wall_min_ms" "$cpu_ms" "$instructions" "$rss_kb" "$size" "${s:-NA}" "${allocs:-NA}" "${abytes:-NA}" "$n" "$cycles" "$ipc" "$l1d_miss" "$cache_miss" "$llc_miss" "$branch_miss" "$l1d_mpki" "$cache_mpki" "$llc_mpki" "$branch_mpki" "$hw_pct" "$load" "$NOTE"
    popd > /dev/null
  done
}

for p in "${progs[@]}"; do
  group=""; args=""; start=1; sha256=""; stack_kb=""; . "./$p/spec"
  ulimit -S -s "${stack_kb:-8192}" 2>/dev/null || echo "run.sh: cannot set the stack limit to ${stack_kb} kB for $p (hard limit $(ulimit -Hs)); deep recursion may fail" >&2
  for l in "${langs[@]}"; do
    src=$l; [ $l != hpl ] || [ -d "$p/hpl" ] || src=lean   # hpl compiles the lean/ source unless the program has its own hpl/
    if [ -d "$p/$src" ]; then measure "$p" "$group" "$l" "" "$p/$src"
    else rec "$p" "$group" "$l" "$l" "$args" GAP NA NA NA NA NA NA NA NA NA NA $NA12 "$(cat "$p/$l.gap" 2>/dev/null || echo "no $p/$l/ and no $p/$l.gap with the reason")"; fi
    # other styles of the Lean source: <program>/lean-<style>/, built by both Lean backends as lean-<style> and hpl-<style>
    if [ $l = lean ] || [ $l = hpl ]; then for v in "$p"/lean-*/; do [ -d "$v" ] && measure "$p" "$group" "$l" "-$(basename "${v#*/lean-}")" "${v%/}"; done; fi
  done
done
[ $mi = 0 ] || meta mimalloc_lean "$(tools/mimalloc-lean.sh "$B/mi" 2>&1 | tail -1) (rows c O2-mi, O3-mi and rust mi: statically linked, malloc/free overridden; allocs NA: the LD_PRELOAD counter cannot see it, the call counts are those of the c and rust rows)"
[ $alloc = 0 ] || meta alloc_libs "$(ldd "$B"/*/c-O3-mimalloc "$B"/*/c-O3-jemalloc 2>/dev/null | grep -ohE '/nix/store/[^ ]*(mimalloc|jemalloc)[^ ]*' | sort -u | tr '\n' ' '); flags: as c O3 and rust, with -l<allocator> before libc (c: -Wl,--no-as-needed; rust: -C linker=tools/alloc-cc); hpl-noreuse: leaner -Z disable=reuse"
meta load_end "$(cut -d' ' -f1-3 /proc/loadavg)"
[ $json = 0 ] || python3 -c 'import csv,json,sys; [print(json.dumps(r)) for r in csv.DictReader(open(sys.argv[1]), delimiter="\t")]' "$OUT"
echo "# records: ${OUT#$ROOT/}   versions, flags and load: ${META#$ROOT/}" >&2
exit $fail
