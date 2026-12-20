// game2: what a real game adds to ../../game, one feature at a time (third argument; rules: ../spec.md). Ball step, systems and
// checksums as in game/rust/main.rs; each feature is one more system over a World. Plain safe Rust: Vecs, an enum quadtree,
// Vec<Vec<u32>> grid buckets, std HashMap (SipHash), Box<dyn Fn> closures.
use std::collections::HashMap;

#[derive(Clone, Copy, Default)]
struct Ent { x: f32, y: f32, vx: f32, vy: f32, t: f32, kind: u32 } // kind: 0 empty slot, 8 ball

const LW: usize = 80;
const LH: usize = 18;
const T: f32 = 32.0;
const BS: f32 = 6.0;
const DT: f32 = 1.0 / 120.0;

fn rnd(mut r: u32) -> u32 { r ^= r << 13; r ^= r >> 17; r ^ (r << 5) }
fn unit(r: u32) -> f32 { (r >> 8) as f32 / 16777216.0 }
fn solid_tile(c: usize, r: usize) -> bool { (r >= 16 && c % 20 < 17) || (r == 11 && c % 16 < 5) || (r >= 13 && c % 32 == 30) }
fn solid(tiles: &[u8], x: f32, y: f32) -> bool {
    if x < 0.0 || x >= LW as f32 * T { return true; }
    if y < 0.0 || y >= LH as f32 * T { return false; }
    tiles[(y / T) as usize * LW + (x / T) as usize] == 1
}
fn tile_left(v: f32) -> f32 { (v / T).floor() * T }
fn spawn_ball(r: u32) -> Ent {
    let r1 = rnd(r);
    let r2 = rnd(r1);
    Ent { x: unit(r) * (LW as f32 * T - BS), y: unit(r1) * 160.0, vx: (unit(r2) - 0.5) * 240.0, vy: 0.0, t: unit(rnd(r2)), kind: 8 }
}
fn ball(tiles: &[u8], e: Ent, r: u32) -> Ent {
    let vy = f32::min(900.0, e.vy + 900.0 * DT);
    let nx = e.x + e.vx * DT;
    let hitx = solid(tiles, if e.vx > 0.0 { nx + BS } else { nx }, e.y + BS * 0.5);
    let x = if hitx { e.x } else { nx };
    let vx = if hitx { -e.vx } else { e.vx };
    let ny = e.y + vy * DT;
    if ny > LH as f32 * T {
        Ent { t: e.t, ..spawn_ball(r) }
    } else if vy > 0.0 && solid(tiles, x + BS * 0.5, ny + BS) {
        Ent { x, y: tile_left(ny + BS) - BS, vx, vy: -(250.0 + unit(r) * 350.0), ..e }
    } else if vy < 0.0 && solid(tiles, x + BS * 0.5, ny) {
        Ent { x, vx, vy: 0.0, ..e }
    } else {
        Ent { x, y: ny, vx, vy, ..e }
    }
}
fn fnv4(h: u64, v: u32) -> u64 {
    const P: u64 = 1099511628211;
    let h = (h ^ (v & 255) as u64).wrapping_mul(P);
    let h = (h ^ (v >> 8 & 255) as u64).wrapping_mul(P);
    let h = (h ^ (v >> 16 & 255) as u64).wrapping_mul(P);
    (h ^ (v >> 24) as u64).wrapping_mul(P)
}
fn bits(f: f32) -> u32 { f.to_bits() }

#[derive(Clone, Copy)]
struct Part { px: f32, py: f32, pz: f32, vx: f32, vy: f32, vz: f32 }

struct World {
    tiles: Vec<u8>,
    balls: Vec<Ent>,
    heat: Vec<f32>,
    rng: u32,
    rng2: u32,
    energy: f32,
    drawn: u64,
    extra: u64,
    prev: Vec<Ent>,
    pairs: Vec<(u32, u32)>,
    crowd: Vec<Ent>,
    ids: Vec<u32>,
    by_id: HashMap<u32, Ent>,
    // simd: structure of arrays
    px: Vec<f32>, py: Vec<f32>, pz: Vec<f32>, vx: Vec<f32>, vy: Vec<f32>, vz: Vec<f32>,
    bots: Vec<Ent>,
    behaviours: Vec<Box<dyn Fn(Ent) -> Ent>>,
}
type Sys = Box<dyn Fn(&mut World)>;

fn stress(w: &mut World) {
    for e in w.balls.iter_mut() {
        w.rng = rnd(w.rng);
        *e = if e.kind == 8 { ball(&w.tiles, *e, w.rng) } else { spawn_ball(w.rng) };
    }
}
fn warm(w: &mut World) { for (h, e) in w.heat.iter_mut().zip(&w.balls) { *h = *h * 0.98 + e.vy.abs() * DT; } }
fn stats(w: &mut World) { w.energy = w.heat.iter().fold(0.0, |a, h| a + h); }
fn render(w: &mut World) { w.drawn = w.balls.iter().fold(w.drawn, |h, e| fnv4(fnv4(h, bits(e.x)), bits(e.y))); }

// trees
fn close(a: &Ent, b: &Ent) -> bool { let dx = a.x - b.x; let dy = a.y - b.y; dx * dx + dy * dy < BS * BS }
enum QT { Leaf(Vec<u32>), Node(Box<[QT; 4]>) }
fn qbuild(balls: &[Ent], ids: Vec<u32>, x0: f32, y0: f32, x1: f32, y1: f32, fuel: u32) -> QT {
    if ids.len() <= 8 || fuel == 0 { return QT::Leaf(ids); }
    let mx = (x0 + x1) * 0.5;
    let my = (y0 + y1) * 0.5;
    let mut q: [Vec<u32>; 4] = Default::default();
    for &i in &ids {
        let e = &balls[i as usize];
        q[(e.x >= mx) as usize + 2 * (e.y >= my) as usize].push(i);
    }
    let [a, b, c, d] = q;
    QT::Node(Box::new([qbuild(balls, a, x0, y0, mx, my, fuel - 1), qbuild(balls, b, mx, y0, x1, my, fuel - 1),
                       qbuild(balls, c, x0, my, mx, y1, fuel - 1), qbuild(balls, d, mx, my, x1, y1, fuel - 1)]))
}
fn qcount(balls: &[Ent], i: usize, e: &Ent, t: &QT, x0: f32, y0: f32, x1: f32, y1: f32) -> u64 {
    match t {
        QT::Leaf(ids) => ids.iter().filter(|&&j| j as usize > i && close(e, &balls[j as usize])).count() as u64,
        QT::Node(c) => {
            let mx = (x0 + x1) * 0.5;
            let my = (y0 + y1) * 0.5;
            let l = e.x - BS < mx;
            let r = e.x + BS >= mx;
            let u = e.y - BS < my;
            let v = e.y + BS >= my;
            (if l && u { qcount(balls, i, e, &c[0], x0, y0, mx, my) } else { 0 }) + (if r && u { qcount(balls, i, e, &c[1], mx, y0, x1, my) } else { 0 }) +
            (if l && v { qcount(balls, i, e, &c[2], x0, my, mx, y1) } else { 0 }) + (if r && v { qcount(balls, i, e, &c[3], mx, my, x1, y1) } else { 0 })
        }
    }
}
fn trees(w: &mut World) {
    let n = w.balls.len();
    let t = qbuild(&w.balls, (0..n as u32).collect(), 0.0, 0.0, 2560.0, 640.0, 10);
    let c: u64 = (0..n).map(|i| qcount(&w.balls, i, &w.balls[i], &t, 0.0, 0.0, 2560.0, 640.0)).sum();
    w.extra = w.extra.wrapping_add(c);
}

// pairs
const GW: usize = 162;
fn cell_of(e: &Ent) -> usize { ((e.y / 16.0) as u32 as usize + 1) * GW + (e.x / 16.0) as u32 as usize + 1 }
fn find_pairs(w: &mut World) {
    let mut grid: Vec<Vec<u32>> = vec![Vec::new(); GW * 42];
    for (i, e) in w.balls.iter().enumerate() { grid[cell_of(e)].push(i as u32); }
    let mut ps = Vec::new();
    for (i, e) in w.balls.iter().enumerate() {
        let c = cell_of(e);
        for dy in 0..3 {
            for dx in 0..3 {
                for &j in &grid[c + dy * GW + dx - GW - 1] {
                    if j as usize > i && close(e, &w.balls[j as usize]) { ps.push((i as u32, j)); }
                }
            }
        }
    }
    w.pairs = ps;
}
fn resolve(w: &mut World) {
    w.extra = w.pairs.iter().fold(w.extra, |s, &(i, j)| s.wrapping_add(i as u64 * 31 + j as u64 + 1));
}

// churn
fn churn(w: &mut World) {
    let mut r = w.rng2;
    let mut dead = 0u64;
    let mut s = 0u64;
    let mut out = Vec::with_capacity(w.crowd.len());
    for e in &w.crowd {
        r = rnd(r);
        if rnd(r) % 16 == 0 { dead += 1; } else { out.push(ball(&w.tiles, *e, r)); }
    }
    for _ in 0..dead {
        r = rnd(r);
        let e = spawn_ball(r);
        s = s.wrapping_add(bits(e.x) as u64);
        out.push(e);
    }
    w.crowd = out;
    w.rng2 = r;
    w.extra = w.extra.wrapping_add(s + dead);
}

// hashmap
fn id_of(i: usize) -> u32 { rnd(rnd(i as u32 + 1)) }
fn lookups(w: &mut World) {
    let mut r = w.rng2;
    let mut s = 0u64;
    let n = w.ids.len();
    for i in 0..n {
        r = rnd(r);
        if let Some(o) = w.by_id.get(&w.ids[(i * 17 + 3) % n]) { s = s.wrapping_add(bits(o.x) as u64); }
        if let Some(e) = w.by_id.get_mut(&w.ids[i]) { *e = if e.kind == 8 { ball(&w.tiles, *e, r) } else { spawn_ball(r) }; }
    }
    w.rng2 = r;
    w.extra = w.extra.wrapping_add(s);
}

// interp
fn stress_interp(w: &mut World) {
    std::mem::swap(&mut w.prev, &mut w.balls);
    for (e, p) in w.balls.iter_mut().zip(&w.prev) {
        w.rng = rnd(w.rng);
        *e = if p.kind == 8 { ball(&w.tiles, *p, w.rng) } else { spawn_ball(w.rng) };
    }
}
fn interp(w: &mut World) {
    w.extra = w.prev.iter().zip(&w.balls).fold(w.extra, |h, (p, c)| fnv4(fnv4(h, bits((p.x + c.x) * 0.5)), bits((p.y + c.y) * 0.5)));
}

// simd
fn particles(w: &mut World) {
    for i in 0..w.px.len() {
        let vy = w.vy[i] - 9.75 * DT;
        let py = w.py[i] + vy * DT;
        w.px[i] = w.px[i] + w.vx[i] * DT;
        w.pz[i] = w.pz[i] + w.vz[i] * DT;
        w.py[i] = if py < 0.0 { -py } else { py };
        w.vy[i] = if py < 0.0 { -vy * 0.5 } else { vy };
    }
}

// dispatch
fn behaviours(c: f32) -> Vec<Box<dyn Fn(Ent) -> Ent>> {
    vec![
        Box::new(move |e| { let x = e.x + e.vx * DT * c; Ent { x: if x >= 2560.0 { x - 2560.0 } else if x < 0.0 { x + 2560.0 } else { x }, ..e } }),
        Box::new(|e| { let vy = e.vy + 9.75 * DT; let y = e.y + vy * DT; if y > 576.0 { Ent { y: 0.0, vy: 0.0, ..e } } else { Ent { y, vy, ..e } } }),
        Box::new(move |e| { let vx = e.vx - e.vy * c * DT; Ent { vx, vy: e.vy + e.vx * c * DT, x: e.x + vx * DT, ..e } }),
        Box::new(|e| e),
    ]
}
fn behave(w: &mut World) {
    let mut s = w.extra;
    for e in w.bots.iter_mut() { *e = w.behaviours[e.kind as usize](*e); s = s.wrapping_add(bits(e.x) as u64); }
    w.extra = s;
}

fn part_sum(w: &World) -> u64 {
    let mut s = 0u64;
    for i in 0..w.px.len() {
        s = s.wrapping_add(bits(w.px[i]) as u64 + bits(w.py[i]) as u64 + bits(w.pz[i]) as u64 + bits(w.vx[i]) as u64 + bits(w.vy[i]) as u64 + bits(w.vz[i]) as u64);
    }
    s
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let k = args.get(0).and_then(|s| s.parse::<usize>().ok()).unwrap_or(1000);
    let steps = args.get(1).and_then(|s| s.parse::<usize>().ok()).unwrap_or(100);
    let feat = args.get(2).map(|s| s.as_str()).unwrap_or("base");
    let mut w = World {
        tiles: (0..LW * LH).map(|i| solid_tile(i % LW, i / LW) as u8).collect(),
        balls: vec![Ent::default(); k], heat: vec![0.0; k], rng: 2463534242, rng2: 88172645, energy: 0.0, drawn: 14695981039346656037, extra: 0,
        prev: Vec::new(), pairs: Vec::new(), crowd: Vec::new(), ids: Vec::new(), by_id: HashMap::new(),
        px: Vec::new(), py: Vec::new(), pz: Vec::new(), vx: Vec::new(), vy: Vec::new(), vz: Vec::new(), bots: Vec::new(), behaviours: Vec::new(),
    };
    let mut sys: Vec<Sys> = vec![Box::new(stress), Box::new(warm), Box::new(stats), Box::new(render)];
    match feat {
        "base" => {}
        "trees" => sys.push(Box::new(trees)),
        "pairs" => { sys.push(Box::new(find_pairs)); sys.push(Box::new(resolve)); }
        "churn" => {
            sys.push(Box::new(churn));
            w.crowd = (0..k).map(|_| { w.rng2 = rnd(w.rng2); spawn_ball(w.rng2) }).collect();
        }
        "hashmap" => {
            sys.push(Box::new(lookups));
            for i in 0..k { w.rng2 = rnd(w.rng2); w.ids.push(id_of(i)); w.by_id.insert(id_of(i), spawn_ball(w.rng2)); }
        }
        "interp" => {
            w.prev = vec![Ent::default(); k];
            sys[0] = Box::new(stress_interp);
            sys.push(Box::new(interp));
        }
        "simd" => {
            sys.push(Box::new(particles));
            for _ in 0..32 * k {
                let mut v = [0.0f32; 6];
                for a in v.iter_mut() { w.rng2 = rnd(w.rng2); *a = unit(w.rng2); }
                w.px.push(v[0] * 100.0); w.py.push(v[1] * 100.0); w.pz.push(v[2] * 100.0);
                w.vx.push((v[3] - 0.5) * 20.0); w.vy.push((v[4] - 0.5) * 20.0); w.vz.push((v[5] - 0.5) * 20.0);
            }
        }
        "dispatch" => {
            let c = args.get(4).and_then(|s| s.parse::<u32>().ok()).unwrap_or(4) as f32;
            w.behaviours = behaviours(c);
            w.bots = (0..4 * k).map(|i| { w.rng2 = rnd(w.rng2); Ent { kind: (i % 4) as u32, ..spawn_ball(w.rng2) } }).collect();
            sys.clear();
            for name in args.get(3).map(|s| s.as_str()).unwrap_or("stress,warm,stats,render,behave").split(',') {
                sys.push(match name {
                    "stress" => Box::new(stress), "warm" => Box::new(warm), "stats" => Box::new(stats), "render" => Box::new(render),
                    "behave" => Box::new(behave),
                    _ => { eprintln!("unknown system {}", name); std::process::exit(2) }
                });
            }
        }
        _ => { eprintln!("unknown feature {}", feat); std::process::exit(2) }
    }
    for _ in 0..steps { for s in &sys { s(&mut w); } }
    let extra = if feat == "simd" { part_sum(&w) } else { w.extra };
    if feat == "base" { println!("{} {}", w.drawn, bits(w.energy)); } else { println!("{} {} {}", w.drawn, bits(w.energy), extra); }
}
