use std::collections::HashMap;
use std::hash::{BuildHasherDefault, Hasher};

#[derive(Default)]
struct IdHasher(u64);
impl Hasher for IdHasher {
    fn finish(&self) -> u64 { self.0 }
    fn write(&mut self, _: &[u8]) { unreachable!() }
    fn write_u64(&mut self, n: u64) { self.0 = n; }
}
use std::hint::black_box;
use std::time::Instant;

fn main() {
    let n: u64 = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(10_000_000);
    let n = black_box(n);
    let t0 = Instant::now();
    let mut m: HashMap<u64, u64, BuildHasherDefault<IdHasher>> = HashMap::default();
    let mut s: u64 = n + 1;
    for i in 0..n {
        s = s.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        let k = (s >> 40) & 0xFFFFF;
        *m.entry(k).or_insert(0) += i;
        if i % 4 == 3 {
            m.remove(&k);
        }
    }
    let mut sum: u64 = 0;
    for (k, v) in &m {
        sum = sum.wrapping_add(k.wrapping_mul(31).wrapping_add(*v));
    }
    let ns = t0.elapsed().as_nanos();
    println!("{} {}", sum.wrapping_mul(1000003).wrapping_add(m.len() as u64), ns);
}
