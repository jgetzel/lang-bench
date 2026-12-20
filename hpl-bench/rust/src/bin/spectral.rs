use std::hint::black_box;
use std::time::Instant;

fn eval_a(i: usize, j: usize) -> f64 {
    1.0 / (((i + j) * (i + j + 1) / 2 + i + 1) as f64)
}

fn mul_av(n: usize, v: &[f64]) -> Vec<f64> {
    (0..n)
        .map(|i| {
            let mut s = 0.0;
            for j in 0..n {
                s += eval_a(i, j) * v[j];
            }
            s
        })
        .collect()
}

fn mul_atv(n: usize, v: &[f64]) -> Vec<f64> {
    (0..n)
        .map(|i| {
            let mut s = 0.0;
            for j in 0..n {
                s += eval_a(j, i) * v[j];
            }
            s
        })
        .collect()
}

fn mul_atav(n: usize, v: &[f64]) -> Vec<f64> {
    mul_atv(n, &mul_av(n, v))
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(1000);
    let n = black_box(n);
    let t0 = Instant::now();
    let mut u = vec![1.0; n];
    let mut v = u.clone();
    for _ in 0..10 {
        v = mul_atav(n, &u);
        u = mul_atav(n, &v);
    }
    let (mut vbv, mut vv) = (0.0, 0.0);
    for i in 0..n {
        vbv += u[i] * v[i];
        vv += v[i] * v[i];
    }
    let r = (vbv / vv).sqrt();
    let ns = t0.elapsed().as_nanos();
    println!("{} {}", black_box(r).to_bits(), ns);
}
