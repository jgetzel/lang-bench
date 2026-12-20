// Entity simulation ("bunnymark" without drawing): see ../c/main.c. Plain structs in Vecs, updated in place.
#[derive(Clone, Copy, Default)]
struct Ent { x: f32, y: f32, vx: f32, vy: f32, t: f32, kind: u32 } // kind: 0 empty slot, 8 ball

const LW: usize = 80;
const LH: usize = 18;
const T: f32 = 32.0;
const BS: f32 = 6.0;
const DT: f32 = 1.0 / 120.0;

fn rnd(mut r: u32) -> u32 { r ^= r << 13; r ^= r >> 17; r ^ (r << 5) }
fn unit(r: u32) -> f32 { (r >> 8) as f32 / 16777216.0 } // in [0,1)

// floor with holes, platforms, pillars
fn solid_tile(c: usize, r: usize) -> bool { (r >= 16 && c % 20 < 17) || (r == 11 && c % 16 < 5) || (r >= 13 && c % 32 == 30) }

// left and right of the level is solid, above and below is air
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

fn main() {
    let mut args = std::env::args().skip(1).map(|s| s.parse::<usize>().ok());
    let k = args.next().flatten().unwrap_or(1000);
    let steps = args.next().flatten().unwrap_or(100);
    let tiles: Vec<u8> = (0..LW * LH).map(|i| solid_tile(i % LW, i / LW) as u8).collect();
    let mut balls = vec![Ent::default(); k];
    let mut heat = vec![0.0f32; k];
    let mut rng: u32 = 2463534242;
    let mut drawn: u64 = 14695981039346656037;
    let mut energy = 0.0f32;
    for _ in 0..steps {
        for e in balls.iter_mut() { // stress: every ball steps; an empty slot gets a ball
            rng = rnd(rng);
            *e = if e.kind == 8 { ball(&tiles, *e, rng) } else { spawn_ball(rng) };
        }
        for (h, e) in heat.iter_mut().zip(&balls) { *h = *h * 0.98 + e.vy.abs() * DT; } // warm
        energy = heat.iter().fold(0.0, |a, h| a + h);
        drawn = balls.iter().fold(drawn, |h, e| fnv4(fnv4(h, e.x.to_bits()), e.y.to_bits())); // render
    }
    println!("{} {}", drawn, energy.to_bits());
}
