use std::arch::x86_64::*;
use std::time::Instant;

fn fill(n: usize, seed: usize) -> Vec<f64> { (0..n).map(|i| ((i * 7 + seed) % 13) as f64 / 8.0).collect() }

#[inline(never)]
fn dot(a: &[f64], b: &[f64], off: usize) -> f64 {
    unsafe {
        let (mut lo, mut hi) = (_mm_setzero_pd(), _mm_setzero_pd());
        for k in 0..a.len() / 4 - 1 {
            let p = 4 * k + off;
            lo = _mm_add_pd(lo, _mm_mul_pd(_mm_loadu_pd(a.as_ptr().add(p)), _mm_loadu_pd(b.as_ptr().add(p))));
            hi = _mm_add_pd(hi, _mm_mul_pd(_mm_loadu_pd(a.as_ptr().add(p + 2)), _mm_loadu_pd(b.as_ptr().add(p + 2))));
        }
        let (mut l, mut h) = ([0f64; 2], [0f64; 2]);
        _mm_storeu_pd(l.as_mut_ptr(), lo); _mm_storeu_pd(h.as_mut_ptr(), hi);
        (l[0] + l[1]) + (h[0] + h[1])
    }
}

#[inline(never)]
fn matmul(n: usize, a: &[f64], b: &[f64]) -> Vec<f64> {
    let mut c = vec![0f64; n * n];
    unsafe {
        for i in 0..n { for k in 0..n {
            let aik = _mm_set1_pd(a[i * n + k]);
            for j in 0..n / 4 {
                let p = i * n + 4 * j; let q = k * n + 4 * j;
                let cp = c.as_mut_ptr().add(p);
                _mm_storeu_pd(cp, _mm_add_pd(_mm_loadu_pd(cp), _mm_mul_pd(aik, _mm_loadu_pd(b.as_ptr().add(q)))));
                _mm_storeu_pd(cp.add(2), _mm_add_pd(_mm_loadu_pd(cp.add(2)), _mm_mul_pd(aik, _mm_loadu_pd(b.as_ptr().add(q + 2)))));
            }
        } }
    }
    c
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let which = args.get(1).map(String::as_str).unwrap_or("dot");
    if which == "dot" {
        let n: usize = args.get(2).and_then(|s| s.parse().ok()).unwrap_or(1048576);
        let (a, b) = (fill(n, 1), fill(n, 2));
        let rounds: usize = args.get(3).and_then(|s| s.parse().ok()).unwrap_or(50);
        let t0 = Instant::now();
        let mut acc = 0f64;
        for r in 0..rounds { acc = acc + dot(&a, &b, r % 4) + r as f64; }
        println!("{} {}", acc.to_bits(), t0.elapsed().as_nanos());
    } else {
        let n: usize = args.get(2).and_then(|s| s.parse().ok()).unwrap_or(512);
        let (a, b) = (fill(n * n, n + 1), fill(n * n, n + 2));
        let rounds: usize = args.get(3).and_then(|s| s.parse().ok()).unwrap_or(1);
        let t0 = Instant::now();
        let mut sum = 0f64;
        for _ in 0..rounds { let c = matmul(n, &a, &b); sum = 0f64; for x in &c { sum += *x; } }
        println!("{} {}", sum.to_bits(), t0.elapsed().as_nanos());
    }
}
