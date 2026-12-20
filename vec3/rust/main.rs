use std::env;

#[derive(Clone, Copy)]
struct V3([f64; 3]);

#[derive(Clone, Copy)]
struct Particle {
    pos: V3,
    vel: V3,
}

fn add(a: V3, b: V3) -> V3 {
    V3([a.0[0] + b.0[0], a.0[1] + b.0[1], a.0[2] + b.0[2]])
}

fn scale(s: f64, a: V3) -> V3 {
    V3([s * a.0[0], s * a.0[1], s * a.0[2]])
}

fn dot(a: V3, b: V3) -> f64 {
    a.0[0] * b.0[0] + a.0[1] * b.0[1] + a.0[2] * b.0[2]
}

fn accel(p: V3) -> V3 {
    let r2 = dot(p, p) + 0.01;
    scale(-1.0 / (r2 * r2.sqrt()), p)
}

fn step(dt: f64, q: Particle) -> Particle {
    let v = add(q.vel, scale(dt, accel(q.pos)));
    Particle { pos: add(q.pos, scale(dt, v)), vel: v }
}

fn sum3(s: f64, a: V3) -> f64 {
    s + a.0[0] + a.0[1] + a.0[2]
}

fn main() {
    let n: u64 = env::args().nth(1).and_then(|a| a.parse().ok()).unwrap_or(100);
    let mut ps: Vec<Particle> = (0..1000usize)
        .map(|i| {
            let x = (i % 17) as f64 - 8.0;
            let y = (i % 13) as f64 - 5.5;
            let z = (i % 11) as f64 * 0.25 + 1.0;
            Particle { pos: V3([x, y, z]), vel: V3([y * 0.1, x * -0.1, 0.05]) }
        })
        .collect();
    for _ in 0..n {
        for p in ps.iter_mut() {
            *p = step(0.001, *p);
        }
    }
    let sp = ps.iter().fold(0.0, |s, q| sum3(s, q.pos));
    let sv = ps.iter().fold(0.0, |s, q| sum3(s, q.vel));
    println!("{} {}", sp.to_bits(), sv.to_bits());
}
