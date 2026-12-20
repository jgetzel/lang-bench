use std::hint::black_box;
use std::rc::Rc;
use std::time::Instant;

#[derive(Clone)]
struct Node {
    l: Option<Rc<Node>>,
    k: u64,
    v: u64,
    r: Option<Rc<Node>>,
}

fn insert(t: &mut Option<Rc<Node>>, k: u64, v: u64) {
    match t {
        None => *t = Some(Rc::new(Node { l: None, k, v, r: None })),
        Some(rc) => {
            let n = Rc::make_mut(rc);
            if k < n.k {
                insert(&mut n.l, k, v)
            } else if n.k < k {
                insert(&mut n.r, k, v)
            } else {
                n.v = v
            }
        }
    }
}

fn find(mut t: &Option<Rc<Node>>, k: u64) -> u64 {
    while let Some(n) = t {
        if k < n.k {
            t = &n.l
        } else if n.k < k {
            t = &n.r
        } else {
            return n.v;
        }
    }
    0
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(1000000);
    let n = black_box(n);
    let t0 = Instant::now();
    let mut x: u64 = 12345;
    let mut t = None;
    let mut versions: Vec<Option<Rc<Node>>> = vec![];
    for i in 0..n {
        x = x.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        insert(&mut t, x >> 40, i as u64);
        if i % 1024 == 0 {
            versions.push(t.clone());
        }
    }
    let mut sum: u64 = 0;
    for t in &versions {
        let mut y: u64 = 99;
        for _ in 0..1000 {
            y = y.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
            sum = sum.wrapping_add(find(t, y >> 40));
        }
    }
    let ns = t0.elapsed().as_nanos();
    println!("{} {}", black_box(sum), ns);
}
