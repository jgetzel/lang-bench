use std::collections::{BTreeMap, BinaryHeap};
fn lcg(x: u64) -> u64 { x.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407) }
fn main() {
    let n: u64 = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(200000);
    let mut r: u64 = 7;
    let mut h = BinaryHeap::new();
    for _ in 0..n { r = lcg(r); h.push(r >> 24); }
    let (mut acc, mut popped) = (0u64, 0u64);
    while !h.is_empty() {
        let x = h.pop().unwrap();
        acc = (acc ^ x).wrapping_mul(1099511628211); popped += 1;
        if popped % 3 == 0 && popped < n { r = lcg(r); h.push(r >> 24); }
    }
    let mut m: BTreeMap<u64, u64> = BTreeMap::new();
    r = 99;
    for i in 0..n { r = lcg(r); m.insert((r >> 30) % (4 * n), i); }
    let (mut hits, mut vsum) = (0u64, 0u64);
    for _ in 0..2 * n { r = lcg(r); if let Some(v) = m.get(&((r >> 30) % (4 * n))) { hits += 1; vsum += v; } }
    let size0 = m.len();
    r = 99;
    for i in 0..n { r = lcg(r); if i % 2 == 0 { m.remove(&((r >> 30) % (4 * n))); } }
    let (mut c, mut s) = (0u64, 0u64);
    for (k, v) in &m { c += 1; s += k * (v % 7); }
    println!("n={} heap={} popped={} map0={} hits={} vsum={} map1={} fold={},{}", n, acc, popped, size0, hits, vsum, m.len(), c, s);
}
