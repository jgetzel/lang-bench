use std::hint::black_box;
use std::time::Instant;

struct Tree {
    item: u64,
    l: Option<Box<Tree>>,
    r: Option<Box<Tree>>,
}

fn make(i: u64, d: usize) -> Box<Tree> {
    if d == 0 {
        Box::new(Tree { item: i, l: None, r: None })
    } else {
        Box::new(Tree { item: i, l: Some(make(2 * i, d - 1)), r: Some(make(2 * i + 1, d - 1)) })
    }
}

fn check(t: &Tree) -> u64 {
    1u64.wrapping_add(t.item)
        .wrapping_add(t.l.as_deref().map_or(0, check))
        .wrapping_add(t.r.as_deref().map_or(0, check))
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(16);
    let n = black_box(n);
    let t0 = Instant::now();
    let long = make(1, n);
    let mut total: u64 = 0;
    let mut d = 4;
    while d <= n {
        for _ in 0..(1usize << (n - d + 4)) {
            total = total.wrapping_add(check(&make(1, d)));
        }
        d += 4;
    }
    total = total.wrapping_add(check(&long));
    let ns = t0.elapsed().as_nanos();
    println!("{} {}", black_box(total), ns);
}
