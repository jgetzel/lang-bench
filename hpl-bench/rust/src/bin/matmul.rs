use std::hint::black_box;
use std::time::Instant;

fn fill(n: usize, seed: usize) -> Vec<f64> {
    (0..n * n).map(|i| ((i * 7 + seed) % 13) as f64 / 8.0).collect()
}

fn matmul(n: usize, a: &[f64], b: &[f64]) -> Vec<f64> {
    let mut c = vec![0.0; n * n];
    for i in 0..n {
        for k in 0..n {
            let aik = a[i * n + k];
            for (cj, bj) in c[i * n..(i + 1) * n].iter_mut().zip(&b[k * n..(k + 1) * n]) {
                *cj += aik * bj;
            }
        }
    }
    c
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(512);
    let n = black_box(n);
    let a = fill(n, n + 1);
    let b = fill(n, n + 2);
    let t0 = Instant::now();
    let c = matmul(n, black_box(&a), black_box(&b));
    let sum: f64 = c.iter().sum();
    let ns = t0.elapsed().as_nanos();
    println!("{} {}", black_box(sum).to_bits(), ns);
}
