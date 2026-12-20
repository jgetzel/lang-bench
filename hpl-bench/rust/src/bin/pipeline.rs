use std::hint::black_box;
use std::time::Instant;

fn gen(n: usize) -> Vec<u64> {
    let mut x: u64 = 88172645463325252;
    (0..n)
        .map(|_| {
            x ^= x << 13;
            x ^= x >> 7;
            x ^= x << 17;
            x
        })
        .collect()
}

fn kernel(xs: &[u64], r: u64) -> u64 {
    xs.iter()
        .filter(|&&x| x % 3 != r % 3)
        .map(|&x| x.wrapping_mul(x).wrapping_add(r))
        .fold(0u64, |a, x| a.wrapping_add(x))
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(1000000);
    let xs = gen(black_box(n));
    let t0 = Instant::now();
    let mut acc: u64 = 0;
    for r in 0..20u64 {
        acc = acc.wrapping_add(kernel(black_box(&xs), r));
    }
    let ns = t0.elapsed().as_nanos();
    println!("{} {}", black_box(acc), ns);
}
