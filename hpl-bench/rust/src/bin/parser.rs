use std::hint::black_box;
use std::time::Instant;

fn gen(n: usize, seed: u64) -> Vec<u8> {
    let mut buf = Vec::with_capacity(n * 10);
    let mut s = seed;
    for i in 0..n {
        s = s.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        let mut v = (s >> 16) % 100000000;
        let mut digits = Vec::new();
        loop {
            digits.push(48 + (v % 10) as u8);
            v /= 10;
            if v == 0 { break; }
        }
        buf.extend(digits.iter().rev());
        buf.push(if i % 4 == 3 { 10 } else { 32 });
    }
    buf
}

fn parse(buf: &[u8]) -> (u64, u64) {
    let (mut sum, mut cur, mut lines) = (0u64, 0u64, 0u64);
    for &c in buf {
        if c.is_ascii_digit() {
            cur = cur.wrapping_mul(10).wrapping_add((c - b'0') as u64);
        } else {
            sum = sum.wrapping_add(cur);
            cur = 0;
            if c == b'\n' { lines += 1; }
        }
    }
    (sum.wrapping_add(cur), lines)
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(10_000_000);
    let n = black_box(n);
    let buf = gen(n, n as u64 + 1);
    let t0 = Instant::now();
    let (sum, lines) = parse(black_box(&buf));
    let ns = t0.elapsed().as_nanos();
    println!("{} {}", sum.wrapping_mul(1000003).wrapping_add(lines), ns);
}
