# lang-bench

The same programs in hpl ([Leaner](https://github.com/jgetzel/leaner), an optimizing Lean 4 compiler whose command is `hpl`), Lean's own compiler, C, Rust, Go, C# and Haskell,
measured for time, instructions, cache behaviour, peak memory, binary size, start-up and allocations. RESULTS.md has the latest
wall-time comparison. `hpl-bench/` holds hpl's own benchmarks and its regression gate (`tools/hpl-at.sh <hpl> gate.sh`).

## Run

    nix develop -c ./run.sh                      # everything: builds, checks every output, measures
    nix develop -c ./run.sh nbody deriv hpl c    # some programs, some languages
    nix develop -c ./run.sh --alloc binarytrees cfold deriv rbtree hpl lean c rust   # also C and Rust with mimalloc and jemalloc, hpl without reuse
    nix develop -c ./run.sh --build-time         # the builds, not the programs: clean build time, CPU, compiler memory, rebuild, stages
    (every ordinary run also fills build_ms, build_cpu_ms, build_stages of each row from one clean build, timed before the row's runs; LB_ROW_BUILDS=0 turns it off, =3 takes the median of 3)
    nix develop -c ./run.sh --build-only json    # then: tools/try.sh json 500000  (one run of every build: seconds, MB, sha256)
    tools/report.py results/<file>.tsv [column]  # the markdown table and geomeans (default column wall_ms)
    tools/profile.sh nbody fn                    # leaner --profile of nbody/lean-fn: the largest site counts

`run.sh`'s header lists the environment variables (HPL, LEANER_LEAN_PATH, HPL_COMMIT, RUNS, CPUS, LB_MEM_MAX) and every column.
Output: one TSV record per (program, language, build) on stdout and in `results/<date>-<host>.tsv`, `--json` for JSON lines;
compiler versions, flags, CPU and load in `results/<date>-<host>.meta.tsv`. A failed build or a wrong output is a record with
`ok=FAIL` and the reason; a missing port is `ok=GAP` with the text of `<program>/<language>.gap`.
Everything runs in a cgroup with a memory limit (12G).

Timings come from a quiet machine (load under 2, cache counters under 1.5; each record carries the load). Point the runs at a
built hpl with `HPL=<checkout>/.lake/build/bin/leaner` (the default is `~/workspace/high-perf-lean`); `tools/ship-hpl.sh` copies a built
hpl into `hpl-ship/` (ignored by git) for another machine with the same Nix store paths. `HPL=... tools/walltime.sh` is the
wall-time run behind RESULTS.md: Rust, Lean and hpl, every row of a program interleaved.

## Programs

| group | program | size | from |
|---|---|---|---|
| kernel | nbody, spectralnorm, mandelbrot, fannkuchredux, binarytrees | spec | Benchmarks Game, the plain entries |
| functional | rbtree, deriv, nqueens, cfold | spec | Koka's test/bench (the Lean 4 benchmarks of 2019) |
| ordinary | json (hand-written parser, generated input), bf (brainfuck interpreter on bench.b) | spec | kostya/benchmarks' tasks |
| real | real-json, real-regex, real-interp, real-dijkstra, real-bytecodevm, real-csv, real-ray, real-kruskal: larger programs (records, closures, hash maps, graphs) in Lean, Rust and C only; Go, C# and Haskell are `.gap`; the C ports are written here from the Rust ones | hpl-bench/real; the kernel-time field the originals print is dropped |
| game | game: K balls, N steps; Lean in natural (`lean/`) and hand-shaped (`lean-hand/`) style | spec | hpl-bench/fgame's ball step |
| shape | vec3 (particles on `Vector Float 3`; `lean-arr`: `#[x, y, z]`), board (tic-tac-toe on `Vector Cell 9`), mat4 (4x4 products as `Array (Array Float)`): fixed-length arrays; C, Rust and Lean only, the other languages `.gap` | spec | written for hpl's shape-driven layout |

`<program>/spec` is a shell fragment: `group`, `args`, `start` (the argument of the start-up run), `sha256` (of the expected
stdout; the comment says what the output is), optionally `stack_kb`. SOURCES.md says where every file comes from and what was changed.

## Fairness rules

1. Same algorithm and data structures in every language; same input; one thread of program code. Runtimes keep their default
   helper threads (Go's and .NET's collectors); runs are not pinned unless CPUS is set. cpu_ms and instructions count all threads.
2. Every run's stdout is checked against the spec's sha256 before anything is measured.
3. Idiomatic safe code a competent user would write: no `unsafe`, no hand SIMD, no tuned Benchmarks Game entries (the "naive
   transliteration" entries #8 for C, Go, C#; where the Game has no plain entry for a language the port is a transliteration of
   the C one, and the file says so). Bounds checks stay on where the language has them.
4. Memory management is each language's own: Go, C#, Haskell allocate and collect; Lean and hpl count references and reuse
   unique cells; C and Rust own their data and update it in place where the program is the only owner (rbtree, cfold) and leak
   or share by Rc where terms are shared (deriv, nqueens: C leaks as Koka's C++ does, Rust uses Rc). Each file's header says which.
5. Flags (also in every meta file): lean -c + leanc -O3 -DNDEBUG with Lean's bundled clang, for Lean and for hpl's C; every hpl row is
   plain `hpl`, which compiles the whole module (the `hpl-noreuse` rows add `--disable reuse`; results files before 2026-12-18 used `--all --release`, those before 2026-11-16 `--all` alone);
   clang -O2 and -O3; rustc --edition 2021 -C opt-level=3; go build; GHC -O2; .NET 10 Release.
6. JIT warm-up: C# is reported three ways. `jit` is a cold process (start-up and JIT inside the time). `jit-warm` runs Main five
   times in one process and reports the median of runs 3 to 5 (tools/Warm.cs; wall time only). `aot` is NativeAOT.
7. Start-up is the median wall time of the program with its `start` argument (a trivial size).
8. Deep recursion (cfold) runs under `ulimit -s` from the spec for every language alike.
9. Wall time is the median of RUNS (5) runs; times and counters come only from a quiet machine.

## Measures that are partial

- allocs: hpl and Lean count `lean_alloc_object` + `lean_alloc_small_object_core` calls from compiled code (not inside the
  runtime library); C and Rust count malloc/calloc/realloc (LD_PRELOAD). Haskell gives bytes (`+RTS -t`) in alloc_bytes.
  Go and C#: NA (no count without code in the program).
- peak_rss_kb has a floor of about 1.5 MB (the measuring parent). bin_bytes of `cs jit` is the .dll without the shared runtime.
- sloc: non-blank lines that are not comment-only, of the language's directory.

## Add a program

1. `mkdir <program>/{lean,c,rust,go,cs,haskell}` with `Main.lean`, `main.c`, `main.rs`, `main.go`, `Main.cs`, `Main.hs`: read the
   size from the arguments, print the result to stdout. hpl compiles `lean/Main.lean` (or `hpl/Main.lean` if there is one);
   `lean-<style>/Main.lean` is built by both Lean backends as `lean-<style>` and `hpl-<style>`.
2. Write `<program>/spec` without sha256; `./run.sh --build-only <program>`; `tools/try.sh <program> <args>` until every build
   prints the same sha256 and the C build takes 0.3 s to 2 s; put that sha256 in the spec.
3. A language that cannot be done: `<program>/<language>.gap` with the reason in one line.
4. Add the files to SOURCES.md; commit.

## Add a language

Add its name to LANGS in run.sh and a `build_<name>` function that fills BUILDS with `build|file for the size|allocs mode|command`
entries (allocs mode: none, preload, ghc, stderr:<binary printing allocs=N>); add its version and flags to the `meta` lines, its
compiler to flake.nix, a source file per program, and a line in the README's flags rule.

## Result labels

`run.sh` and `tools/walltime.sh` name result files `DATE-LABEL`. LABEL is the hostname by default. `--label=cpu` (or `LB_LABEL=cpu` in the environment) uses a CPU label instead, such as `ryzen-5-5600x`, for results you publish; the flag wins over the variable.

## Contributing

A one-person research project: bug reports are welcome, outside pull requests are not taken for now.
