use std::sync::Arc;
use std::time::Instant;
struct ANode { l: Option<Arc<ANode>>, r: Option<Arc<ANode>>, v: u64 }
struct Node { l: Option<Box<Node>>, r: Option<Box<Node>>, v: u64 }
fn mka(d: u32, c: &mut u64) -> Option<Arc<ANode>> { if d == 0 { return None } let mut n = Arc::new(ANode { l: None, r: None, v: 0 }); { let m = Arc::get_mut(&mut n).unwrap(); m.l = mka(d - 1, c); m.r = mka(d - 1, c); m.v = *c; *c += 1; } Some(n) }
fn mkb(d: u32, c: &mut u64) -> Option<Box<Node>> { if d == 0 { return None } let mut n = Box::new(Node { l: None, r: None, v: 0 }); n.l = mkb(d - 1, c); n.r = mkb(d - 1, c); n.v = *c; *c += 1; Some(n) }
fn suma(n: &Option<Arc<ANode>>) -> u64 { match n { None => 0, Some(n) => { let (l, r) = (n.l.clone(), n.r.clone()); let s = n.v + suma(&l) + suma(&r); drop(l); drop(r); s } } }
fn sumb(n: &Option<Box<Node>>) -> u64 { match n { None => 0, Some(n) => n.v + sumb(&n.l) + sumb(&n.r) } }
fn bump(n: &mut Option<Box<Node>>) { if let Some(n) = n { n.v += 1; bump(&mut n.l); bump(&mut n.r); } }
fn subs<'a>(n: &'a mut Option<Box<Node>>, d: u32, cut: u32, out: &mut Vec<&'a mut Option<Box<Node>>>) {
    if d == cut { out.push(n); return }
    if let Some(b) = n { subs(&mut b.l, d + 1, cut, out); subs(&mut b.r, d + 1, cut, out); }
}
fn min_max(mut v: Vec<u64>) -> (u64, u64) { v.sort(); (v[0], v[v.len() - 1]) }
fn main() {
    let a: Vec<String> = std::env::args().collect();
    let (d, t, r): (u32, usize, usize) = (a[1].parse().unwrap(), a[2].parse().unwrap(), a[3].parse().unwrap());
    let reps = 2;
    let mut c = 0; let wa = mka(d, &mut c); let mut c2 = 0; let wb = mkb(d, &mut c2);
    let mut ta = vec![]; let mut tb = vec![]; let mut sa = 0; let mut sb = 0;
    for _ in 0..r {
        let t0 = Instant::now();
        let s: Vec<u64> = std::thread::scope(|sc| { let hs: Vec<_> = (0..t).map(|_| { let w = wa.clone(); sc.spawn(move || { let mut s = 0; for _ in 0..reps { s += suma(&w) } s }) }).collect(); hs.into_iter().map(|h| h.join().unwrap()).collect() });
        ta.push(t0.elapsed().as_nanos() as u64); sa = s[0];
        let t0 = Instant::now();
        let s: Vec<u64> = std::thread::scope(|sc| { let hs: Vec<_> = (0..t).map(|_| { let w = &wb; sc.spawn(move || { let mut s = 0; for _ in 0..reps { s += sumb(w) } s }) }).collect(); hs.into_iter().map(|h| h.join().unwrap()).collect() });
        tb.push(t0.elapsed().as_nanos() as u64); sb = s[0];
    }
    let (m, x) = min_max(ta); println!("rust-arc-clone-per-child\t{}\t{}\t{}\t{}", t, m, sa, x);
    let (m, x) = min_max(tb); println!("rust-scoped-borrow\t{}\t{}\t{}\t{}", t, m, sb, x);
    let mut th = vec![]; let mut root = mkb(d, &mut 0); let mut last = 0;
    for _ in 0..r {
        root = mkb(d, &mut 0);
        let mut jobs = vec![]; subs(&mut root, 0, 6, &mut jobs);
        let jobs: Vec<std::sync::Mutex<Option<&mut Option<Box<Node>>>>> = jobs.into_iter().map(|j| std::sync::Mutex::new(Some(j))).collect();
        let next = std::sync::atomic::AtomicUsize::new(0);
        let t0 = Instant::now();
        std::thread::scope(|sc| { for _ in 0..t { sc.spawn(|| loop { let i = next.fetch_add(1, std::sync::atomic::Ordering::Relaxed); if i >= jobs.len() { break } let j = jobs[i].lock().unwrap().take().unwrap(); bump(j); }); } });
        th.push(t0.elapsed().as_nanos() as u64);
        drop(jobs); last = sumb(&root);
    }
    let _ = &root; let (m, x) = min_max(th); println!("rust-handoff-scoped-mut\t{}\t{}\t{}\t{}", t, m, last, x);
}
