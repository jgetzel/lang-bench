use std::hint::black_box;
use std::time::Instant;

#[derive(Clone, Copy)]
struct Body { x: f64, y: f64, z: f64, vx: f64, vy: f64, vz: f64, mass: f64 }

const PI: f64 = 3.141592653589793;
const SOLAR_MASS: f64 = 4.0 * PI * PI;
const DPY: f64 = 365.24;

fn init_bodies() -> [Body; 5] {
    [
        Body { x: 0.0, y: 0.0, z: 0.0, vx: 0.0, vy: 0.0, vz: 0.0, mass: SOLAR_MASS },
        Body { x: 4.84143144246472090e+00, y: -1.16032004402742839e+00, z: -1.03622044471123109e-01,
               vx: 1.66007664274403694e-03*DPY, vy: 7.69901118419740425e-03*DPY, vz: -6.90460016972063023e-05*DPY,
               mass: 9.54791938424326609e-04*SOLAR_MASS },
        Body { x: 8.34336671824457987e+00, y: 4.12479856412430479e+00, z: -4.03523417114321381e-01,
               vx: -2.76742510726862411e-03*DPY, vy: 4.99852801234917238e-03*DPY, vz: 2.30417297573763929e-05*DPY,
               mass: 2.85885980666130812e-04*SOLAR_MASS },
        Body { x: 1.28943695621391310e+01, y: -1.51111514016986312e+01, z: -2.23307578892655734e-01,
               vx: 2.96460137564761618e-03*DPY, vy: 2.37847173959480950e-03*DPY, vz: -2.96589568540237556e-05*DPY,
               mass: 4.36624404335156298e-05*SOLAR_MASS },
        Body { x: 1.53796971148509165e+01, y: -2.59193146099879641e+01, z: 1.79258772950371181e-01,
               vx: 2.68067772490389322e-03*DPY, vy: 1.62824170038242295e-03*DPY, vz: -9.51592254519715870e-05*DPY,
               mass: 5.15138902046611451e-05*SOLAR_MASS },
    ]
}

fn offset_momentum(bs: &mut [Body; 5]) {
    let (mut px, mut py, mut pz) = (0.0, 0.0, 0.0);
    for b in bs.iter() {
        px += b.vx * b.mass;
        py += b.vy * b.mass;
        pz += b.vz * b.mass;
    }
    bs[0].vx = -px / SOLAR_MASS;
    bs[0].vy = -py / SOLAR_MASS;
    bs[0].vz = -pz / SOLAR_MASS;
}

fn advance(bs: &mut [Body; 5], dt: f64) {
    let n = bs.len();
    for i in 0..n {
        for j in i + 1..n {
            let (bi, bj) = (bs[i], bs[j]);
            let dx = bi.x - bj.x;
            let dy = bi.y - bj.y;
            let dz = bi.z - bj.z;
            let d2 = dx * dx + dy * dy + dz * dz;
            let mag = dt / (d2 * d2.sqrt());
            let mj = bj.mass * mag;
            let mi = bi.mass * mag;
            bs[i].vx = bi.vx - dx * mj;
            bs[i].vy = bi.vy - dy * mj;
            bs[i].vz = bi.vz - dz * mj;
            bs[j].vx = bj.vx + dx * mi;
            bs[j].vy = bj.vy + dy * mi;
            bs[j].vz = bj.vz + dz * mi;
        }
    }
    for b in bs.iter_mut() {
        b.x += dt * b.vx;
        b.y += dt * b.vy;
        b.z += dt * b.vz;
    }
}

fn energy(bs: &[Body; 5]) -> f64 {
    let mut e = 0.0;
    for i in 0..bs.len() {
        let b = bs[i];
        e += 0.5 * b.mass * (b.vx * b.vx + b.vy * b.vy + b.vz * b.vz);
        for c in &bs[i + 1..] {
            let dx = b.x - c.x;
            let dy = b.y - c.y;
            let dz = b.z - c.z;
            e -= b.mass * c.mass / (dx * dx + dy * dy + dz * dz).sqrt();
        }
    }
    e
}

fn main() {
    let n: u64 = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(5_000_000);
    let n = black_box(n);
    let t0 = Instant::now();
    let mut bs = init_bodies();
    offset_momentum(&mut bs);
    for _ in 0..n {
        advance(&mut bs, black_box(0.01));
    }
    let e = energy(&bs);
    let ns = t0.elapsed().as_nanos();
    println!("{} {}", black_box(e).to_bits(), ns);
}
