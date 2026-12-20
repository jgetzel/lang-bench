// n-body. Transliterated from the Benchmarks Game's plain C program nbody.gcc-8 (../c/main.c); the Game has no plain Rust entry.
struct Body { x: f64, y: f64, z: f64, vx: f64, vy: f64, vz: f64, mass: f64 }

const PI: f64 = 3.141592653589793;
const SOLAR_MASS: f64 = 4.0 * PI * PI;
const DAYS_PER_YEAR: f64 = 365.24;

fn offset_momentum(bodies: &mut [Body]) {
    let (mut px, mut py, mut pz) = (0.0, 0.0, 0.0);
    for b in bodies.iter() {
        px += b.vx * b.mass;
        py += b.vy * b.mass;
        pz += b.vz * b.mass;
    }
    let b = &mut bodies[0];
    b.vx = -px / SOLAR_MASS;
    b.vy = -py / SOLAR_MASS;
    b.vz = -pz / SOLAR_MASS;
}

fn energy(bodies: &[Body]) -> f64 {
    let mut e = 0.0;
    for (i, b) in bodies.iter().enumerate() {
        let sq = b.vx * b.vx + b.vy * b.vy + b.vz * b.vz;
        e += 0.5 * b.mass * sq;
        for b2 in &bodies[i + 1..] {
            let (dx, dy, dz) = (b.x - b2.x, b.y - b2.y, b.z - b2.z);
            let dsq = dx * dx + dy * dy + dz * dz;
            e -= (b.mass * b2.mass) / dsq.sqrt();
        }
    }
    e
}

fn advance(bodies: &mut [Body], dt: f64) {
    for i in 0..bodies.len() {
        let (head, tail) = bodies.split_at_mut(i + 1);
        let b = &mut head[i];
        for b2 in tail {
            let (dx, dy, dz) = (b.x - b2.x, b.y - b2.y, b.z - b2.z);
            let dsq = dx * dx + dy * dy + dz * dz;
            let mag = dt / (dsq * dsq.sqrt());

            let mj = b2.mass * mag;
            b.vx -= dx * mj;
            b.vy -= dy * mj;
            b.vz -= dz * mj;

            let mi = b.mass * mag;
            b2.vx += dx * mi;
            b2.vy += dy * mi;
            b2.vz += dz * mi;
        }
    }
    for b in bodies {
        b.x += b.vx * dt;
        b.y += b.vy * dt;
        b.z += b.vz * dt;
    }
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(1000);
    let d = DAYS_PER_YEAR;
    let mut bodies = [
        Body { x: 0.0, y: 0.0, z: 0.0, vx: 0.0, vy: 0.0, vz: 0.0, mass: SOLAR_MASS },
        Body { x: 4.84143144246472090e+00, y: -1.16032004402742839e+00, z: -1.03622044471123109e-01,
               vx: 1.66007664274403694e-03 * d, vy: 7.69901118419740425e-03 * d, vz: -6.90460016972063023e-05 * d,
               mass: 9.54791938424326609e-04 * SOLAR_MASS },
        Body { x: 8.34336671824457987e+00, y: 4.12479856412430479e+00, z: -4.03523417114321381e-01,
               vx: -2.76742510726862411e-03 * d, vy: 4.99852801234917238e-03 * d, vz: 2.30417297573763929e-05 * d,
               mass: 2.85885980666130812e-04 * SOLAR_MASS },
        Body { x: 1.28943695621391310e+01, y: -1.51111514016986312e+01, z: -2.23307578892655734e-01,
               vx: 2.96460137564761618e-03 * d, vy: 2.37847173959480950e-03 * d, vz: -2.96589568540237556e-05 * d,
               mass: 4.36624404335156298e-05 * SOLAR_MASS },
        Body { x: 1.53796971148509165e+01, y: -2.59193146099879641e+01, z: 1.79258772950371181e-01,
               vx: 2.68067772490389322e-03 * d, vy: 1.62824170038242295e-03 * d, vz: -9.51592254519715870e-05 * d,
               mass: 5.15138902046611451e-05 * SOLAR_MASS },
    ];
    offset_momentum(&mut bodies);
    println!("{:.9}", energy(&bodies));
    for _ in 0..n {
        advance(&mut bodies, 0.01);
    }
    println!("{:.9}", energy(&bodies));
}
