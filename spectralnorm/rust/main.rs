// spectral-norm. Transliterated from the Benchmarks Game's plain C program spectralnorm.gcc-8 (../c/main.c); the Game's Rust entries are parallel.
fn eval_a(i: usize, j: usize) -> f64 { 1.0 / ((i + j) * (i + j + 1) / 2 + i + 1) as f64 }

fn eval_a_times_u(u: &[f64], au: &mut [f64]) {
    for (i, r) in au.iter_mut().enumerate() {
        *r = 0.0;
        for (j, x) in u.iter().enumerate() { *r += eval_a(i, j) * x; }
    }
}

fn eval_at_times_u(u: &[f64], au: &mut [f64]) {
    for (i, r) in au.iter_mut().enumerate() {
        *r = 0.0;
        for (j, x) in u.iter().enumerate() { *r += eval_a(j, i) * x; }
    }
}

fn eval_ata_times_u(u: &[f64], atau: &mut [f64]) {
    let mut v = vec![0.0; u.len()];
    eval_a_times_u(u, &mut v);
    eval_at_times_u(&v, atau);
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(100);
    let mut u = vec![1.0; n];
    let mut v = vec![0.0; n];
    for _ in 0..10 {
        eval_ata_times_u(&u, &mut v);
        eval_ata_times_u(&v, &mut u);
    }
    let (mut vbv, mut vv) = (0.0, 0.0);
    for i in 0..n {
        vbv += u[i] * v[i];
        vv += v[i] * v[i];
    }
    println!("{:.9}", (vbv / vv).sqrt());
}
