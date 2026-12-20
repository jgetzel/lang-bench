#[path = "../rsalloc.rs"] mod rsalloc;
#[global_allocator] static A: rsalloc::Count = rsalloc::Count;
#[derive(Clone, Copy)] struct Ent { x: u64, y: u64, vx: u64, vy: u64 }
fn nxt(s: u64) -> u64 { s.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407) }
fn fnv(h: u64, v: u64) -> u64 { (h ^ v).wrapping_mul(1099511628211) }
fn step(f: u64, w: &mut [Ent]) {
    for e in w.iter_mut() {
        let vx = (e.vx.wrapping_mul(5).wrapping_add(e.x).wrapping_add(f)) & 63;
        let vy = (e.vy.wrapping_mul(3).wrapping_add(e.y).wrapping_add(f.wrapping_mul(7))) & 63;
        *e = Ent { x: (e.x + vx) & 1023, y: (e.y + vy) & 1023, vx, vy };
    }
}
fn hashw(w: &[Ent]) -> u64 { w.iter().fold(14695981039346656037u64, |h, e| fnv(fnv(fnv(fnv(h, e.x), e.y), e.vx), e.vy)) }
fn main() {
    let a: Vec<String> = std::env::args().collect();
    let (n, nf): (usize, usize) = (a[2].parse().unwrap(), a[3].parse().unwrap());
    let mut s = 12345u64;
    let mut w = Vec::with_capacity(n);
    for _ in 0..n {
        s = nxt(s); let x = (s >> 33) & 1023; s = nxt(s); let y = (s >> 33) & 1023;
        s = nxt(s); let vx = (s >> 33) & 63; s = nxt(s); let vy = (s >> 33) & 63;
        w.push(Ent { x, y, vx, vy });
    }
    let mut hist = vec![w.clone(); 8];
    let mut r = w.clone();
    let mut acc = 0u64;
    for f in 0..nf {
        step(f as u64, &mut w);
        hist[f % 8].copy_from_slice(&w);
        if f % 16 == 15 {
            r.copy_from_slice(&hist[(f + 1) % 8]);
            for g in f - 6..=f { step(g as u64, &mut r); }
            acc = fnv(acc, hashw(&r));
        }
    }
    println!("{}", fnv(acc, hashw(&w)));
    rsalloc::report();
}
