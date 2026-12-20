use std::hint::black_box;
use std::time::Instant;

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(16777216);
    let n = black_box(n);
    let a: Vec<f64> = (0..n).map(|i| ((i * 7 + 3) % 13) as f64 / 8.0).collect();
    let t0 = Instant::now();
    let mut p = vec![0.0; n];
    let mut run = 0.0;
    for i in 0..n {
        run += a[i];
        p[i] = run;
    }
    let mut dot = 0.0;
    for i in 0..n {
        dot += a[i] * p[i];
    }
    let ns = t0.elapsed().as_nanos();
    println!("{} {}", black_box(dot).to_bits(), ns);
}
