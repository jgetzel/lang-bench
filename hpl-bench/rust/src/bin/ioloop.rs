use std::cell::Cell;
use std::hint::black_box;
use std::time::Instant;

extern "C" {
    fn io_bench_ffi(x: u64) -> u64;
}

#[inline(never)]
fn kernel(buf: &[u8], sum: &Cell<u64>, energy: &Cell<f64>, hits: &Cell<u64>, mut hist: Vec<u64>) -> Vec<u64> {
    for i in 0..buf.len() {
        let b = buf[i];
        sum.set(sum.get().wrapping_add(b as u64));
        energy.set(energy.get() * 0.999 + b as u64 as f64);
        if b > 200 {
            hits.set(hits.get() + 1);
        }
        let m = unsafe { io_bench_ffi((b as u64).wrapping_add(i as u64)) };
        let k = (m % 16) as usize;
        hist[k] = hist[k].wrapping_add(m);
    }
    hist
}

fn gen(n: usize, seed: u64) -> Vec<u8> {
    let mut s = seed;
    let mut a = Vec::with_capacity(n);
    for _ in 0..n {
        s = s.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        a.push((s >> 56) as u8);
    }
    a
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(10_000_000);
    let buf = gen(black_box(n), 42);
    let (sum, energy, hits) = (Cell::new(0u64), Cell::new(0.0f64), Cell::new(0u64));
    let t0 = Instant::now();
    let hist = kernel(black_box(&buf), &sum, &energy, &hits, vec![0u64; 16]);
    let ns = t0.elapsed().as_nanos();
    let ck = hist.iter().fold(sum.get().wrapping_add(energy.get().to_bits()).wrapping_add(hits.get()), |c, &h| c.wrapping_mul(31).wrapping_add(h));
    println!("{} {}", black_box(ck), ns);
}
