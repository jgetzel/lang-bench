use std::alloc::{GlobalAlloc, Layout, System};
use std::sync::atomic::{AtomicU64, Ordering::Relaxed};
use std::time::Instant;

struct Counting;
static ALLOCS: AtomicU64 = AtomicU64::new(0);
unsafe impl GlobalAlloc for Counting {
    unsafe fn alloc(&self, l: Layout) -> *mut u8 { ALLOCS.fetch_add(1, Relaxed); System.alloc(l) }
    unsafe fn dealloc(&self, p: *mut u8, l: Layout) { System.dealloc(p, l) }
    unsafe fn realloc(&self, p: *mut u8, l: Layout, n: usize) -> *mut u8 { ALLOCS.fetch_add(1, Relaxed); System.realloc(p, l, n) }
}
#[global_allocator]
static A: Counting = Counting;

#[derive(Clone, Copy, Default)]
struct Ent { x: f32, y: f32, vx: f32, vy: f32, t: f32, kind: u32 }

#[derive(Clone, Copy, Default)]
struct St {
    px: f32, py: f32, vx: f32, vy: f32, level: u32, coins: u32, coins0: u32, deaths: u32, mode: u32, ground: u32,
    face: u32, shake: f32, rng: u32, pnext: u32, tick: u32,
}

struct World {
    s: St, tiles: Vec<Ent>, enemies: Vec<Ent>, parts: Vec<Ent>, balls: Vec<Ent>, heat: Vec<f32>,
    climb: bool, live: usize, energy: f32, drawn: u64,
}

const LW: usize = 80;
const LH: usize = 18;
const NE: usize = 16;
const NP: usize = 256;
const T: f32 = 32.0;
const PW: f32 = 24.0;
const PH: f32 = 30.0;
const ES: f32 = 28.0;
const BS: f32 = 6.0;
const DT: f32 = 1.0 / 120.0;

const LEVELS: [&[&str]; 3] = [
  &["", "", "", "", "", "", "", "", "", "", "",
    "                              ooo",
    "                             #####                         ooo",
    "            ooo                             o  o          #####",
    "           #####       ##                  ###  ###                    #",
    " P      #          E   ##       ^^                 E             E    ##     G",
    "####################################   ######################   ################",
    "####################################   ######################   ################"],
  &["", "", "", "", "", "", "", "", "",
    "                                        ooo",
    "                                       #####",
    "                    o                                   o   o   o",
    "                   ###         ####           ###",
    "             ###                      E                ##  ##  ##",
    "        ###            ##           #####                              ###",
    " P                E         ^^             ^^^    E                 ^^   E    G",
    "###########   ###########################################   ####################",
    "###########   ###########################################   ####################"],
  &["", "", "", "", "", "", "",
    "                                                              o",
    "                                                             ###",
    "                         o",
    "                        ###              o o o          ###       ###",
    "               o                E",
    "              ###             #####   #########    ##                  ##",
    "      o                                                                    o",
    "     ###   ##       ###                              E          ^     ####",
    " P            ^^^        E  ^^    ^^^^^^^^^^^   E  ######    ########         G",
    "########   #########   ##########################################   ############",
    "########   #########   ##########################################   ############"]];

fn rnd(r: u32) -> u32 { let r = r ^ (r << 13); let r = r ^ (r >> 17); r ^ (r << 5) }
fn unit(r: u32) -> f32 { (r >> 8) as f32 / 16777216.0 }
fn min900(v: f32) -> f32 { if 900.0 <= v { 900.0 } else { v } }
fn kind_of(c: u8) -> u32 { match c { b'#' => 1, b'o' => 2, b'G' => 3, b'^' => 4, _ => 0 } }
fn tile_ix(x: f32, y: f32) -> usize { (y / T) as u32 as usize * LW + (x / T) as u32 as usize }
fn tile_at(tiles: &[Ent], x: f32, y: f32) -> u32 {
    if x < 0.0 || x >= LW as f32 * T { 1 } else if y < 0.0 || y >= LH as f32 * T { 0 } else { tiles[tile_ix(x, y)].kind }
}
fn solid(tiles: &[Ent], x: f32, y: f32) -> bool { tile_at(tiles, x, y) == 1 }
fn tile_left(v: f32) -> f32 { (v / T).floor() * T }
fn die(s: &mut St) { s.deaths += 1; s.coins = s.coins0; s.mode = 0; s.shake = 12.0 }

fn load(w: &mut World) {
    let lvl = LEVELS[w.s.level as usize];
    w.s.vx = 0.0; w.s.vy = 0.0; w.s.mode = 1; w.s.ground = 0;
    w.enemies.fill(Ent::default());
    let mut ne = 0;
    for r in 0..LH {
        let row = lvl[r].as_bytes();
        for c in 0..LW {
            let ch = if c < row.len() { row[c] } else { 32 };
            let (x, y) = (c as f32 * T, r as f32 * T);
            w.tiles[r * LW + c] = Ent { x, y, vx: 0.0, vy: 0.0, t: 0.0, kind: kind_of(ch) };
            if ch == b'P' { w.s.px = x + 4.0; w.s.py = y + 2.0 }
            if ch == b'E' && ne < NE { w.enemies[ne] = Ent { x: x + 2.0, y: y + 4.0, vx: -60.0, vy: 0.0, t: 0.0, kind: 5 }; ne += 1 }
        }
    }
}

fn move_x(tiles: &[Ent], s: &mut St) {
    let nx = s.px + s.vx * DT;
    let y1 = s.py + PH - 0.01;
    if s.vx > 0.0 && (solid(tiles, nx + PW, s.py) || solid(tiles, nx + PW, y1)) { s.px = tile_left(nx + PW) - PW; s.vx = 0.0 }
    else if s.vx < 0.0 && (solid(tiles, nx, s.py) || solid(tiles, nx, y1)) { s.px = tile_left(nx) + T; s.vx = 0.0 }
    else { s.px = nx }
}

fn move_y(tiles: &[Ent], s: &mut St) {
    let ny = s.py + s.vy * DT;
    let x1 = s.px + PW - 0.01;
    if s.vy >= 0.0 && (solid(tiles, s.px, ny + PH) || solid(tiles, x1, ny + PH)) { s.py = tile_left(ny + PH) - PH; s.vy = 0.0; s.ground = 1 }
    else if s.vy < 0.0 && (solid(tiles, s.px, ny) || solid(tiles, x1, ny)) { s.py = tile_left(ny) + T; s.vy = 0.0; s.ground = 0 }
    else { s.py = ny; s.ground = 0 }
}

fn burst(w: &mut World, n: usize, x: f32, y: f32, spd: f32, up: f32, life: f32, kind: u32) {
    for _ in 0..n {
        let r1 = rnd(w.s.rng);
        let r = rnd(r1);
        w.parts[w.s.pnext as usize % NP] =
            Ent { x, y, vx: (unit(r1) - 0.5) * spd, vy: -unit(r) * up, t: life * (0.5 + 0.5 * unit(r1)), kind };
        w.s.rng = r;
        w.s.pnext = w.s.pnext.wrapping_add(1);
    }
}

fn touch(w: &mut World, x: f32, y: f32) {
    let k = tile_at(&w.tiles, x, y);
    if k == 2 { w.s.coins += 1; w.tiles[tile_ix(x, y)].kind = 0 }
    else if k == 3 && w.s.mode == 1 {
        w.s.level += 1; w.s.coins0 = w.s.coins;
        w.s.mode = if (w.s.level as usize) < LEVELS.len() { 0 } else { 2 }
    } else if k == 4 && w.s.mode == 1 { die(&mut w.s) }
}

fn enemies(w: &mut World) {
    for i in 0..NE {
        let mut e = w.enemies[i];
        if e.kind != 5 { continue }
        let nx = e.x + e.vx * DT;
        let ahead = if e.vx > 0.0 { nx + ES } else { nx };
        if solid(&w.tiles, ahead, e.y + 14.0) || !solid(&w.tiles, ahead, e.y + ES + 2.0) { e.vx = -e.vx } else { e.x = nx }
        let s = &mut w.s;
        let hit = s.px < e.x + ES && e.x < s.px + PW && s.py < e.y + ES && e.y < s.py + PH;
        if hit && s.vy > 0.0 && s.py + PH - e.y < 16.0 {
            e.kind = 0;
            w.enemies[i] = e;
            s.vy = -400.0; s.shake = 6.0;
            burst(w, 12, e.x + 14.0, e.y + 14.0, 400.0, 300.0, 0.6, 9);
        } else {
            w.enemies[i] = e;
            if hit && s.mode == 1 { die(s) }
        }
    }
}

fn rules(w: &mut World, input: u32) {
    if input & 8 != 0 { w.s.level = 0; w.s.coins = 0; w.s.coins0 = 0; w.s.deaths = 0; return load(w) }
    if w.s.mode == 0 { return load(w) }
    if w.s.mode == 2 { w.s.vx = 0.0; w.s.vy = 0.0; return }
    let vx: f32 = (if input & 2 != 0 { 220.0 } else { 0.0 }) - (if input & 1 != 0 { 220.0 } else { 0.0 });
    let jump = input & 4 != 0;
    let jumped = jump && w.s.ground == 1;
    let vy = if jumped { -620.0 } else if !jump && w.s.vy < -200.0 { -200.0 } else { min900(w.s.vy + 1800.0 * DT) };
    let ground0 = w.s.ground;
    w.s.face = if vx < 0.0 { 1 } else if vx > 0.0 { 0 } else { w.s.face };
    w.s.vx = vx; w.s.vy = vy;
    move_x(&w.tiles, &mut w.s);
    move_y(&w.tiles, &mut w.s);
    if w.s.py > LH as f32 * T { return die(&mut w.s) }
    if jumped || (ground0 == 0 && w.s.ground == 1 && vy > 300.0) {
        burst(w, 5, w.s.px + PW * 0.5, w.s.py + PH - 2.0, 160.0, 70.0, 0.35, 6)
    }
    touch(w, w.s.px + 2.0, w.s.py + 2.0);
    touch(w, w.s.px + PW - 2.0, w.s.py + 2.0);
    touch(w, w.s.px + 6.0, w.s.py + PH - 4.0);
    touch(w, w.s.px + PW - 6.0, w.s.py + PH - 4.0);
    enemies(w)
}

fn particles(w: &mut World) {
    for e in w.parts.iter_mut() {
        if e.kind == 0 { continue }
        let t = e.t - DT;
        if t <= 0.0 { e.kind = 0 } else { e.x += e.vx * DT; e.y += e.vy * DT; e.vy += 500.0 * DT; e.t = t }
    }
}

fn spawn_ball(r: u32) -> Ent {
    let r1 = rnd(r);
    let r2 = rnd(r1);
    Ent { x: unit(r) * (LW as f32 * T - BS), y: unit(r1) * 160.0, vx: (unit(r2) - 0.5) * 240.0, vy: 0.0, t: unit(rnd(r2)), kind: 8 }
}

fn ball(tiles: &[Ent], e: Ent, r: u32) -> Ent {
    let vy = min900(e.vy + 900.0 * DT);
    let nx = e.x + e.vx * DT;
    let hitx = solid(tiles, if e.vx > 0.0 { nx + BS } else { nx }, e.y + BS * 0.5);
    let x = if hitx { e.x } else { nx };
    let vx = if hitx { -e.vx } else { e.vx };
    let ny = e.y + vy * DT;
    if ny > LH as f32 * T { Ent { t: e.t, ..spawn_ball(r) } }
    else if vy > 0.0 && solid(tiles, x + BS * 0.5, ny + BS) { Ent { x, y: tile_left(ny + BS) - BS, vx, vy: -(250.0 + unit(r) * 350.0), ..e } }
    else if vy < 0.0 && solid(tiles, x + BS * 0.5, ny) { Ent { x, vx, vy: 0.0, ..e } }
    else { Ent { x, y: ny, vx, vy, ..e } }
}

fn stress(w: &mut World) {
    let mut r = w.s.rng;
    for e in w.balls.iter_mut() {
        r = rnd(r);
        *e = if e.kind == 8 { ball(&w.tiles, *e, r) } else { spawn_ball(r) };
    }
    w.s.rng = r;
}

fn fnv4(h: u64, v: u32) -> u64 {
    let p: u64 = 1099511628211;
    let h = (h ^ (v & 255) as u64).wrapping_mul(p);
    let h = (h ^ ((v >> 8) & 255) as u64).wrapping_mul(p);
    let h = (h ^ ((v >> 16) & 255) as u64).wrapping_mul(p);
    (h ^ (v >> 24) as u64).wrapping_mul(p)
}

fn tk(tiles: &[Ent], c: i32, r: i32) -> u32 {
    if c < 0 || c >= 80 { 1 } else if r < 0 || r >= 18 { 0 } else { tiles[(r * 80 + c) as usize].kind }
}

fn bot(w: &mut World) -> u32 {
    let s = &w.s;
    let c = ((s.px + 12.0) / T) as i32;
    let r = ((s.py + 29.0) / T) as i32;
    let wall = tk(&w.tiles, c + 1, r) == 1;
    if s.ground == 1 {
        let e = ((s.px + 2.0) / T) as i32;
        let sp = ((s.px + 30.0) / T) as i32;
        let near = w.enemies.iter().any(|e| e.kind == 5 && e.x > s.px && e.x - s.px < 80.0 && (e.y - s.py).abs() < 48.0);
        let jump = tk(&w.tiles, e, r + 1) != 1 || tk(&w.tiles, sp, r) == 4
            || (tk(&w.tiles, c + 3, r - 2) == 1 && tk(&w.tiles, c + 2, r - 2) != 1) || near;
        w.climb = !jump && wall && s.vx == 0.0;
        2 | if jump || w.climb { 4 } else { 0 }
    } else { 2 | if if w.climb { wall } else { s.vy < 0.0 } { 4 } else { 0 } }
}

fn frame(w: &mut World) {
    let input = bot(w);
    let (c0, d0) = (w.s.coins, w.s.deaths);
    rules(w, input);
    let (cx, cy) = (w.s.px + PW * 0.5, w.s.py + PH * 0.5);
    if w.s.coins > c0 { burst(w, 8, cx, cy, 260.0, 260.0, 0.6, 7) }
    if w.s.deaths > d0 { burst(w, 24, cx, cy, 500.0, 500.0, 0.8, 9) }
    particles(w);
    stress(w);
    for (h, e) in w.heat.iter_mut().zip(&w.balls) { *h = *h * 0.98 + e.vy.abs() * DT }
    w.live = w.parts.iter().filter(|e| e.kind != 0).count();
    w.energy = w.heat.iter().fold(0.0, |t, h| t + h);
    w.drawn = w.balls.iter().fold(w.drawn, |h, e| fnv4(fnv4(h, e.x.to_bits()), e.y.to_bits()));
    w.s.shake *= 0.93;
    w.s.tick += 1;
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let k: usize = args[1].parse().unwrap();
    let steps: usize = args[2].parse().unwrap();
    let mut w = World {
        s: St { rng: 2463534242, ..St::default() },
        tiles: vec![Ent::default(); LW * LH], enemies: vec![Ent::default(); NE], parts: vec![Ent::default(); NP],
        balls: vec![Ent::default(); k], heat: vec![0.0; k], climb: false, live: 0, energy: 0.0, drawn: 14695981039346656037,
    };
    let mut al: Vec<u64> = Vec::with_capacity(steps);
    let (mut sum, mut worst) = (0u128, 0u128);
    for _ in 0..steps {
        let a0 = ALLOCS.load(Relaxed);
        let t0 = Instant::now();
        frame(&mut w);
        let t = t0.elapsed().as_nanos();
        al.push(ALLOCS.load(Relaxed) - a0);
        sum += t;
        worst = worst.max(t);
    }
    let mut ck: u64 = 14695981039346656037;
    for es in [&w.tiles, &w.enemies, &w.parts, &w.balls] {
        for e in es.iter() {
            ck = fnv4(fnv4(fnv4(fnv4(fnv4(fnv4(ck, e.x.to_bits()), e.y.to_bits()), e.vx.to_bits()), e.vy.to_bits()), e.t.to_bits()), e.kind);
        }
    }
    let s = &w.s;
    println!("fgame balls {k}\nfgame steps {steps}\nfgame checksum {ck}\nfgame drawn {}\nfgame live {}\nfgame energy_bits {}\nfgame level {}\nfgame coins {}\nfgame deaths {}\nfgame px_bits {}\nfgame rng {}",
        w.drawn, w.live, w.energy.to_bits(), s.level, s.coins, s.deaths, s.px.to_bits(), s.rng);
    println!("fgame time step_ns_avg={} step_ns_worst={worst}", sum / steps.max(1) as u128);
    let mut m: Vec<u64> = al[steps / 10..].to_vec();
    m.sort();
    println!("fgame allocs p50={} max={} measured={}", if m.is_empty() { 0 } else { m[(m.len() + 1) / 2 - 1] }, m.last().copied().unwrap_or(0), m.iter().sum::<u64>());
}
