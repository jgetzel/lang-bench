# Results

Wall time on an AMD Ryzen 5 5600X (6 cores, 12 threads), 2026-12-20, for the 36 programs that have both a Rust and a Lean version. Each binary ran once to verify its output against the spec's sha256 (every run matched), then 7 timed runs with all languages for a program interleaved and the order rotated each round. Times are the median, in milliseconds. Not pinned to cores.

| Geometric mean | Ratio |
|---|---|
| hpl / Rust | 0.980 |
| hpl / stock Lean | 0.341 |
| Rust / stock Lean | 0.348 |

hpl is ahead of Rust on the allocation-heavy programs (binarytrees, cfold, deriv, nqueens, rbtree), where Rust allocates through the system malloc or `Rc`, and behind on the fixed-length array programs (vec3 9.6x, mat4 6.9x, board 3.4x) and nbody (1.5x). It is slower than stock Lean on cfold and deriv.

Toolchains: rustc 1.99.0 (`--edition 2021 -C opt-level=3`); Lean 4.37.0-rc2 (`lean -c`, then `leanc -O3 -DNDEBUG`); hpl at its initial public release (`--runtime leaner`, then `leanc -O3 -DNDEBUG` with hpl's release toolchain); clang 21.1.8.

| Program | Rust | Lean | hpl | hpl / Rust | hpl / Lean |
|---|---:|---:|---:|---:|---:|
| bf | 1621 | 17915 | 1361 | 0.84 | 0.08 |
| binarytrees | 1830 | 469 | 312 | 0.17 | 0.67 |
| board | 174 | 1066 | 595 | 3.42 | 0.56 |
| cfold | 459 | 134 | 160 | 0.35 | 1.19 |
| deriv | 1916 | 715 | 797 | 0.42 | 1.12 |
| fannkuchredux | 155 | 814 | 185 | 1.20 | 0.23 |
| game | 373 | 879 | 356 | 0.96 | 0.41 |
| game2-base | 437 | 855 | 357 | 0.82 | 0.42 |
| game2-base-fn | 435 | 863 | 359 | 0.82 | 0.42 |
| game2-churn | 259 | 492 | 193 | 0.75 | 0.39 |
| game2-churn-fn | 260 | 525 | 203 | 0.78 | 0.39 |
| game2-dispatch | 391 | 571 | 358 | 0.92 | 0.63 |
| game2-hashmap | 502 | 1141 | 415 | 0.83 | 0.36 |
| game2-hashmap-fn | 503 | 1191 | 437 | 0.87 | 0.37 |
| game2-interp | 226 | 394 | 194 | 0.86 | 0.49 |
| game2-interp-fn | 225 | 458 | 193 | 0.86 | 0.42 |
| game2-pairs | 221 | 368 | 281 | 1.27 | 0.76 |
| game2-pairs-fn | 221 | 454 | 278 | 1.25 | 0.61 |
| game2-simd | 140 | 661 | 150 | 1.08 | 0.23 |
| game2-trees | 241 | 501 | 326 | 1.35 | 0.65 |
| json | 695 | 3479 | 549 | 0.79 | 0.16 |
| mandelbrot | 206 | 4903 | 201 | 0.98 | 0.04 |
| mat4 | 213 | 15363 | 1477 | 6.93 | 0.10 |
| nbody | 632 | 5911 | 946 | 1.50 | 0.16 |
| nqueens | 1534 | 991 | 569 | 0.37 | 0.57 |
| rbtree | 1072 | 1291 | 630 | 0.59 | 0.49 |
| real-bytecodevm | 67.9 | 593 | 94.8 | 1.40 | 0.16 |
| real-csv | 185 | 463 | 223 | 1.21 | 0.48 |
| real-dijkstra | 70.2 | 266 | 71.4 | 1.02 | 0.27 |
| real-interp | 226 | 611 | 219 | 0.97 | 0.36 |
| real-json | 72.2 | 181 | 45.8 | 0.63 | 0.25 |
| real-kruskal | 157 | 377 | 198 | 1.26 | 0.52 |
| real-ray | 68.0 | 343 | 72.3 | 1.06 | 0.21 |
| real-regex | 382 | 305 | 223 | 0.58 | 0.73 |
| spectralnorm | 163 | 854 | 162 | 0.99 | 0.19 |
| vec3 | 253 | 14571 | 2421 | 9.55 | 0.17 |

Records: `results/2026-12-20-1000-ryzen-5-5600x.tsv` and its `.meta.tsv`.
