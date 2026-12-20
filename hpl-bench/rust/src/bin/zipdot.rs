use std::hint::black_box;
use std::time::Instant;

fn gen(n: usize, seed: usize) -> Vec<f64> {
    (0..n).map(|i| ((i * 7 + seed) % 13) as f64 / 8.0).collect()
}

fn kernel(xs: &[f64], ys: &[f64], s: f64) -> f64 {
    xs.iter().zip(ys).map(|(a, b)| a * b + s).map(|x| x * 0.5).fold(0.0, |a, x| a + x)
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(1000000);
    let xs = gen(black_box(n), 1);
    let ys = gen(black_box(n), 2);
    let t0 = Instant::now();
    let mut acc = 0.0;
    for r in 0..20 {
        acc += kernel(black_box(&xs), black_box(&ys), r as f64);
    }
    let ns = t0.elapsed().as_nanos();
    println!("{} {}", black_box(acc).to_bits(), ns);
}
