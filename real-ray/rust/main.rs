// Rust port of ../lean/Ray.lean: same scene, same arithmetic order, same output.
use std::ops::{Add, Mul, Sub};

#[derive(Clone, Copy)]
struct V3 {
    x: f64,
    y: f64,
    z: f64,
}

impl Add for V3 {
    type Output = V3;
    fn add(self, b: V3) -> V3 { V3 { x: self.x + b.x, y: self.y + b.y, z: self.z + b.z } }
}
impl Sub for V3 {
    type Output = V3;
    fn sub(self, b: V3) -> V3 { V3 { x: self.x - b.x, y: self.y - b.y, z: self.z - b.z } }
}
impl Mul<V3> for f64 {
    type Output = V3;
    fn mul(self, a: V3) -> V3 { V3 { x: self * a.x, y: self * a.y, z: self * a.z } }
}

impl V3 {
    fn dot(self, b: V3) -> f64 { self.x * b.x + self.y * b.y + self.z * b.z }
    fn norm(self) -> V3 { (1.0 / self.dot(self).sqrt()) * self }
}

// Lean's Float max/min semantics on NaN-free input.
fn fmax(a: f64, b: f64) -> f64 { if a < b { b } else { a } }
fn fmin(a: f64, b: f64) -> f64 { if a < b { a } else { b } }

struct Sphere {
    c: V3,
    r: f64,
    albedo: f64,
}

fn hit_sphere(s: &Sphere, o: V3, d: V3) -> Option<f64> {
    let oc = o - s.c;
    let b = oc.dot(d);
    let c = oc.dot(oc) - s.r * s.r;
    let disc = b * b - c;
    if disc < 0.0 {
        return None;
    }
    let t = -b - disc.sqrt();
    if t > 1e-4 { Some(t) } else { None }
}

fn closest(spheres: &[Sphere], o: V3, d: V3) -> Option<(f64, usize)> {
    let mut best: Option<(f64, usize)> = None;
    for (i, s) in spheres.iter().enumerate() {
        if let Some(t) = hit_sphere(s, o, d) {
            match best {
                Some((bt, _)) if t >= bt => {}
                _ => best = Some((t, i)),
            }
        }
    }
    best
}

const LIGHT: V3 = V3 { x: 5.0, y: 8.0, z: -3.0 };

fn shade(spheres: &[Sphere], o: V3, d: V3) -> f64 {
    match closest(spheres, o, d) {
        None => 0.1 + 0.2 * (d.y + 1.0),
        Some((t, idx)) => {
            let s = &spheres[idx];
            let p = o + t * d;
            let n = (p - s.c).norm();
            let l = (LIGHT - p).norm();
            let lit = if closest(spheres, p, l).is_some() { 0.2 } else { 1.0 };
            let diff = fmax(0.0, n.dot(l));
            s.albedo * (0.15 + 0.85 * diff * lit)
        }
    }
}

fn scene(k: usize) -> Vec<Sphere> {
    let mut a = vec![Sphere { c: V3 { x: 0.0, y: -1000.0, z: 0.0 }, r: 999.0, albedo: 0.6 }];
    for i in 0..k {
        let f = i as f64;
        a.push(Sphere {
            c: V3 { x: (f - k as f64 / 2.0) * 1.3, y: 0.3 * (f * 1.7).sin(), z: 6.0 + (f * 0.9).cos() * 2.0 },
            r: 0.5 + 0.2 * f.sin(),
            albedo: 0.4 + 0.5 * (f * 2.3).sin().abs(),
        });
    }
    a
}

fn render(w: usize, h: usize, spheres: &[Sphere]) -> u64 {
    let mut acc: u64 = 1469598103934665603;
    let o = V3 { x: 0.0, y: 1.0, z: -4.0 };
    for j in 0..h {
        for i in 0..w {
            let u = (i as f64 + 0.5) / w as f64 * 2.0 - 1.0;
            let v = 1.0 - (j as f64 + 0.5) / h as f64 * 2.0;
            let d = V3 { x: u, y: v * h as f64 / w as f64, z: 1.5 }.norm();
            let c = shade(spheres, o, d);
            let q = (255.0 * fmin(1.0, fmax(0.0, c))).floor() as u8;
            acc = (acc ^ q as u64).wrapping_mul(1099511628211);
        }
    }
    acc
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(400);
    let h = render(n, n * 3 / 4, &scene(24));
    println!("{} {}", h, n);
}
