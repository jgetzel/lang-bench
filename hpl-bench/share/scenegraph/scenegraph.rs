#[path = "../rsalloc.rs"] mod rsalloc;
#[global_allocator] static A: rsalloc::Count = rsalloc::Count;
fn fnv(h: u64, v: u64) -> u64 { (h ^ v).wrapping_mul(1099511628211) }
fn nxt(s: u64) -> u64 { s.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407) }
fn loc0(i: u64) -> u64 { i.wrapping_mul(2654435761) & 1023 }
struct Node { loc: u64, world: u64, kid: [*mut Node; 4] }
unsafe fn refresh(n: *mut Node, pw: u64) { (*n).world = pw + (*n).loc; for j in 0..4 { let k = (*n).kid[j]; if !k.is_null() { refresh(k, (*n).world); } } }
fn main() {
    let a: Vec<String> = std::env::args().collect();
    let ptr = a[1] == "ptr";
    let (l, nf): (usize, usize) = (a[2].parse().unwrap(), a[3].parse().unwrap());
    let mut n = 1usize; let mut w = 1usize; for _ in 1..l { w *= 4; n += w; }
    let mut loc: Vec<u64> = (0..n as u64).map(loc0).collect(); let mut wor = vec![0u64; n];
    let mut nodes: Vec<Node> = (0..n as u64).map(|i| Node { loc: loc0(i), world: 0, kid: [std::ptr::null_mut(); 4] }).collect();
    let base = nodes.as_mut_ptr();
    for i in 0..n { for j in 0..4 { if 4 * i + 1 + j < n { unsafe { (*base.add(i)).kid[j] = base.add(4 * i + 1 + j); } } } }
    let (mut s, mut acc) = (7u64, 0u64);
    for f in 0..nf as u64 {
        for _ in 0..64 {
            s = nxt(s); let id = ((s >> 33) % n as u64) as usize;
            if ptr { unsafe { (*base.add(id)).loc = ((*base.add(id)).loc + f + 1) & 1023; } } else { loc[id] = (loc[id] + f + 1) & 1023; }
        }
        if ptr { unsafe { refresh(base, 0); } }
        else { wor[0] = loc[0]; for i in 1..n { wor[i] = wor[(i - 1) / 4] + loc[i]; } }
        for _ in 0..256 { s = nxt(s); let id = ((s >> 33) % n as u64) as usize; acc = fnv(acc, if ptr { unsafe { (*base.add(id)).world } } else { wor[id] }); }
    }
    println!("{}", acc);
    rsalloc::report();
}
