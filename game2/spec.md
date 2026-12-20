# game2: what a real game adds

One program (`lean/Main.lean`, `c/main.c`, `rust/main.rs`), run as `main K STEPS FEATURE [SYSTEMS CONSTANT]`; one directory per feature
(`game2-<feature>/`, symlinks to the sources) so that each cost is its own row. The base is `game`'s step: the same ball, tile map, four
systems (stress, warm, stats, render) and the same output; `game2-base` has the game's sha256 (218670c5…), so the harness costs nothing by itself.
Every other feature adds systems after those four (interp: one before, and stress reads the kept balls) and prints a third number.

Output: `<drawn> <energy bits> <extra>` (no third number for base). All arithmetic is Float32 / UInt32 / UInt64 wrapping, no FMA; the
sources are the same algorithm in each language and the outputs equal by sha256.

Common: `rng` is game's; `rng2 = 88172645` is the features' own xorshift32 stream (`rnd`); `spawnBall r` makes an entity; `close a b`:
dx*dx+dy*dy < BS*BS in Float32.

| feature | what it adds | extra (checksum) |
|---|---|---|
| trees | quadtree over indices of the balls, region 0,0..2560,640, split at the midpoint (x >= mx right, y >= my down; quadrant order: left-up, right-up, left-down, right-down); leaf when 8 items or fewer or depth 10; query: visit the quadrants overlapping [x-BS, x+BS] (left if x-BS < mx, right if x+BS >= mx, same for y); count j > i with close | sum over steps of the counts |
| pairs | grid of 16x16 cells, 160x37 plus one cell of padding all round (162 columns, 42 rows); every ball in its cell; for each i the 3x3 cells around, j > i and close: the pair (i, j) is appended to the pair array; then a fold | sum over pairs of i*31 + j + 1 |
| churn | crowd: K entities from spawnBall of rng2's stream; each step in order: r = rnd r; dies if rnd r % 16 == 0, else moves (ball with r); then the dead count d new entities (r = rnd r; spawnBall r) are appended | sum of the new entities' x bits + d |
| hashmap | ids id_i = rnd(rnd(i+1)), K entities (spawnBall of rng2's stream, in id order); each step for i in order: r = rnd r; add the x bits of the entity of id (i*17+3) mod K; replace entity i's by ball(e, r) (spawnBall r if kind is not 8) | the sum of the x bits |
| interp | the balls before stress are kept; after render: FNV chain (as render) over ((prev.x + x) * 0.5, (prev.y + y) * 0.5) | the chain's hash (starts at 0, carried over steps) |
| simd | 32K particles (six rnd draws each: positions unit*100, velocities (unit-0.5)*20); a step: vy -= 9.75*DT; py += vy*DT; px += vx*DT; pz += vz*DT; below the floor: py = -py, vy = -vy*0.5 | the sum of the bits of all six fields at the end |
| dispatch | 4K bots (spawnBall, kind = i mod 4 is the behaviour: drift, fall, orbit, idle; constant c from the arguments); the system list is the names of the fourth argument, in order | the sum of the bots' x bits over steps |

`game2-dispatch/lean/Main.lean` is its own file (the shared Lean core with only the dispatch feature): with the runtime system list in the same
program as the others, hpl passed the World through Lean's layout (an O(n) conversion of the Ent array per step) in the other features' loop as well (2x the instructions of base, measured).

Style rules: Lean is natural functional Lean (World rebuilt with `{ w with .. }`, `World → World` systems, mapM in StateM, Std.HashMap, an
inductive quadtree, closures in an Array); C uses arrays, a node pool, a counting-sorted grid, an open-addressing table, function pointers;
Rust uses Vecs, an enum quadtree, Vec<Vec<u32>> buckets, std HashMap with its default hasher, Box<dyn Fn>. simd is an Array of structures in
Lean (Array Part), structure of arrays in C and Rust. interp keeps the previous balls by sharing in Lean and by swapping two buffers in C and Rust.
