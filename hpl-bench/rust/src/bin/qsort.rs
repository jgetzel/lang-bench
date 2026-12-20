use std::hint::black_box;
use std::time::Instant;

fn gen(n: usize) -> Vec<u64> {
    let mut x: u64 = 12345;
    (0..n)
        .map(|_| {
            x = x.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
            x >> 16
        })
        .collect()
}

fn qsort(a: &mut [u64]) {
    if a.len() < 2 {
        return;
    }
    let p = a[a.len() - 1];
    let mut i = 0;
    for j in 0..a.len() - 1 {
        if a[j] < p {
            a.swap(i, j);
            i += 1;
        }
    }
    let last = a.len() - 1;
    a.swap(i, last);
    let (l, r) = a.split_at_mut(i);
    qsort(l);
    qsort(&mut r[1..]);
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(1000000);
    let n = black_box(n);
    let mut a = gen(n);
    let t0 = Instant::now();
    qsort(black_box(&mut a));
    let mut sum: u64 = 0;
    for (i, &v) in a.iter().enumerate() {
        sum = sum.wrapping_add(v.wrapping_mul(i as u64 + 1));
    }
    let ns = t0.elapsed().as_nanos();
    println!("{} {}", black_box(sum), ns);
}
