# Sources

Reference suites, cloned read-only beside this repository under ~/workspace/lang-bench-refs/ (2026-11-13). Each address was
checked by cloning it.

| key | URL | commit | licence | used for |
|---|---|---|---|---|
| BG | https://salsa.debian.org/benchmarksgame-team/benchmarksgame.git (programs: public/download/benchmarksgame-sourcecode.zip in it) | 40296663ed350d5fe4a6ab5e367bab61cb77c219 | 3-clause BSD (LICENSE.md) | kernels |
| KOKA | https://github.com/koka-lang/koka.git, test/bench | 7e9c1e593a46b704c915832c2da702b7ec41f45f | Apache 2.0 | functional group |
| KOSTYA | https://github.com/kostya/benchmarks.git | 5bc68b3705fddd0fdb16b8748c4f2c73e1032a43 | MIT | bf, json |
| LEAN4 | https://github.com/leanprover/lean4.git, tests/bench at v4.35.0 | eb6cafb7290e8bd5f2937522d8d804f58f02bafc | Apache 2.0 | nothing copied: at v4.35.0 it has deriv, const_fold, rbmap only in other languages (.hs, .ml, .swift), the Lean sources are gone; Koka's copies of the 2019 Lean files were taken |
| AWFY | https://github.com/smarr/are-we-fast-yet.git | 74306fec151070fd07157cefeacf19e7e0bcdc89 | MIT (LICENSE.md) | nothing copied; its rules (same algorithm, idiomatic, no tuned variants) are the model for README "Fairness rules" |
| HPL | ~/workspace/high-perf-lean (local, same owner) | 1adcd8677 | local | Lean sources, tools |

Copied files keep their own copyright headers; the licences above apply to them.

| file here | source | changed |
|---|---|---|
| nbody/c/main.c | BG nbody/nbody.gcc-8.gcc | none |
| nbody/go/main.go | BG nbody/nbody.go-8.go | none |
| nbody/cs/Main.cs | BG nbody/nbody.csharp-8.csharp | none |
| nbody/rust/main.rs, nbody/haskell/Main.hs | written here | transliteration of the C entry; the Game has no plain single-threaded safe entry (reason in each file) |
| spectralnorm/c/main.c | BG spectralnorm/spectralnorm.gcc-8.gcc | none |
| spectralnorm/go/main.go | BG spectralnorm/spectralnorm.go-8.go | none |
| spectralnorm/cs/Main.cs | BG spectralnorm/spectralnorm.csharp-8.csharp | none |
| spectralnorm/rust/main.rs, spectralnorm/haskell/Main.hs | written here | transliteration of the C entry; the Game has no plain single-threaded safe entry (reason in each file) |
| mandelbrot/c/main.c | BG mandelbrot/mandelbrot.gcc-8.gcc | none |
| mandelbrot/go/main.go | BG mandelbrot/mandelbrot.go-8.go | none |
| mandelbrot/cs/Main.cs | BG mandelbrot/mandelbrot.csharp-8.csharp | none |
| mandelbrot/rust/main.rs, mandelbrot/haskell/Main.hs | written here | transliteration of the C entry; the Game has no plain single-threaded safe entry (reason in each file) |
| fannkuchredux/c/main.c | BG fannkuchredux/fannkuchredux.gcc-8.gcc | none |
| fannkuchredux/go/main.go | BG fannkuchredux/fannkuchredux.go-8.go | none |
| fannkuchredux/cs/Main.cs | BG fannkuchredux/fannkuchredux.csharp-8.csharp | none |
| fannkuchredux/rust/main.rs, fannkuchredux/haskell/Main.hs | written here | transliteration of the C entry; the Game has no plain single-threaded safe entry (reason in each file) |
| nbody/lean/Main.lean, spectralnorm/lean/Main.lean | HPL bench/lean/NBody.lean, SpectralNorm.lean | the Game's output format; n-body: the C entry's operation order; no timing code |
| mandelbrot/lean, fannkuchredux/lean, binarytrees/lean | written here | same work as the C entry |
| binarytrees/c/main.c | BG binarytrees/binarytrees.gcc | none |
| binarytrees/go/main.go | BG binarytrees/binarytrees.go-7.go | none |
| binarytrees/haskell/Main.hs | BG binarytrees/binarytrees.ghc-2.ghc | none |
| binarytrees/rust, binarytrees/cs | written here | transliteration of the C entry; the Game's are parallel |
| rbtree/haskell/Main.hs | KOKA test/bench/haskell/rbtree.hs | the size is the argument |
| deriv/haskell/Main.hs | KOKA test/bench/haskell/deriv.hs | the size is the argument |
| nqueens/haskell/Main.hs | KOKA test/bench/haskell/nqueens.hs | the size is the argument; Int type signatures |
| cfold/haskell/Main.hs | KOKA test/bench/haskell/cfold.hs | the size is the argument; main rewritten as a do block |
| rbtree/lean/Main.lean | KOKA test/bench/lean/rbtree.lean | today's Lean syntax; N is the argument |
| deriv/lean/Main.lean | KOKA test/bench/lean/deriv.lean | today's Lean syntax; N is the argument; count is a Nat; toString removed |
| deriv/c/main.c | KOKA test/bench/cpp/deriv.cpp | ported from C++ to C |
| nqueens/lean, cfold/lean, and the c, rust, go, cs ports of the four functional programs | written here | ported from the Haskell files above |
| bf/bench.b | KOSTYA brainfuck/bench.b | none |
| bf/*/ | written here | the design of KOSTYA brainfuck/bf.c, bf.rs, go/bf/bf.go, bf.cs, bf-marray.hs (quiet mode); no socket notification, no self-test |
| json/lean/Main.lean | HPL bench/real/lean/Json.lean | value type, parser, get?, count unchanged; new generator and main |
| json/* (others) | written here | the task of KOSTYA json/ (parse coordinates, sum them) with a hand-written parser instead of libraries |
| game/* | HPL bench/fgame/Natural.lean, Hand.lean (ball, spawnBall, stress, warm, stats/total, render, fnv4, rnd, unit) | a generated tile map instead of the levels; ports written here |
| {fannkuchredux,nbody,spectralnorm,mandelbrot,bf,json}/lean-fn/Main.lean | written here (2026-11-13) from each program's lean/Main.lean | functional style, same input and output; json: parser kept, generator and query rewritten |
| tools/hwc.sh, tools/annot_stub.c, tools/clang-cc | HPL bench/hwc.sh, tests/annot_stub.c, tools/clang-cc | none (a source line added) |
| real-{json,regex,interp,dijkstra,bytecodevm,csv,ray,kruskal}/lean/Main.lean | HPL bench/real/lean/{Json,Regex,Interp,Dijkstra,BytecodeVM,Csv,Ray,Kruskal}.lean | dijkstra, bytecodevm, csv, ray, kruskal: the `IO.monoNanosNow` calls and the printed nanoseconds removed (the output must be deterministic) |
| real-*/rust/main.rs | HPL bench/real/rust/src/bin/{json,regex,interp,dijkstra,bytecodevm,csv,ray,kruskal}.rs | same five: `Instant` and the printed nanoseconds removed; the others none |
| real-*/{go,cs,haskell}.gap | written here | no such port exists; the reason is in each file |
| real-{kruskal,ray,dijkstra,csv,bytecodevm,json,regex,interp}/c/main.c | written here (2026-12-18) from real-*/rust/main.rs | plain C, same algorithm, generated input and output as the Rust port. No library types: growable arrays are a pointer, length and capacity doubled by realloc; strings are NUL-terminated or a pointer, length and capacity buffer (json); hash maps (csv, interp) are open addressing with linear probing, FNV-1a, growth at 3/4 load, keys borrowed (csv owns its aggregate keys); kruskal sorts with qsort over pointers where Rust has sort_unstable_by_key. bytecodevm and interp: operators are an enum chosen at parse time, where Rust matches on the operator string. interp: reference-counted arrays with copy on write (Rc::make_mut), environments cloned and merged back as in Rust. json: bytes, not chars (identical on the ASCII input; errors print the byte); compress and pretty append into one buffer where Rust joins strings. regex: shared immutable nodes, never freed (as deriv and nqueens in C); Rust uses Rc, the derivative engine and structural equality are the same. Rust's panicking bounds checks have no C counterpart |
| {board,vec3,mat4}/rust/main.rs | written here (2026-12-18) from {board,vec3,mat4}/c/main.c | the same structs passed by value, the same operations in the same order; board's result is a tuple |
| vec3/, board/, mat4/ (lean, lean-arr, c, *.gap) | written here | for hpl's shape-driven layout: natural Lean on fixed-length arrays and a plain C port of each |
