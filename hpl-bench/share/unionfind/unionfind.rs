#[path = "../rsalloc.rs"] mod rsalloc;
#[global_allocator] static A: rsalloc::Count = rsalloc::Count;
fn fnv(h: u64, v: u64) -> u64 { (h ^ v).wrapping_mul(1099511628211) }
fn nxt(s: u64) -> u64 { s.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407) }
fn find_i(p: &mut [usize], x: usize) -> usize { if p[x] == x { return x; } let r = find_i(p, p[x]); p[x] = r; r }
fn root_i(p: &[usize], mut x: usize) -> usize { while p[x] != x { x = p[x]; } x }
struct Node { parent: *mut Node }
unsafe fn find_p(x: *mut Node) -> *mut Node { if (*x).parent == x { return x; } let r = find_p((*x).parent); (*x).parent = r; r }
unsafe fn root_p(mut x: *mut Node) -> *mut Node { while (*x).parent != x { x = (*x).parent; } x }
fn main() {
    let a: Vec<String> = std::env::args().collect();
    let ptr = a[1] == "ptr";
    let (k, e): (u32, usize) = (a[2].parse().unwrap(), a[3].parse().unwrap());
    let v = 1usize << k; let mask = (v - 1) as u64;
    let mut p: Vec<usize> = (0..v).collect(); let mut snap: Vec<usize> = Vec::new();
    let mut np: Vec<Node> = (0..v).map(|_| Node { parent: std::ptr::null_mut() }).collect();
    let base = np.as_mut_ptr(); for i in 0..v { unsafe { (*base.add(i)).parent = base.add(i); } }
    let mut nsnap: Vec<Node> = Vec::new();
    let (mut s, mut sum, mut cnt) = (99u64, 0u64, 0u64);
    for j in 0..e {
        s = nxt(s); let u = ((s >> 33) & mask) as usize; s = nxt(s); let w = ((s >> 33) & mask) as usize;
        let merged;
        unsafe {
            if ptr { let (ru, rv) = (find_p(base.add(u)), find_p(base.add(w))); merged = ru != rv; if merged { (*ru).parent = rv; } }
            else { let (ru, rv) = (find_i(&mut p, u), find_i(&mut p, w)); merged = ru != rv; if merged { p[ru] = rv; } }
        }
        if merged {
            cnt += 1; sum += j as u64;
            if cnt as usize == v / 2 {
                if ptr { nsnap = (0..v).map(|_| Node { parent: std::ptr::null_mut() }).collect(); let nb = nsnap.as_mut_ptr(); for i in 0..v { unsafe { (*nb.add(i)).parent = nb.offset((*base.add(i)).parent.offset_from(base)); } } }
                else { snap = p.clone(); }
            }
        }
    }
    let mut acc = fnv(fnv(0, sum), cnt);
    for _ in 0..v {
        s = nxt(s); let x = ((s >> 33) & mask) as usize; s = nxt(s); let y = ((s >> 33) & mask) as usize;
        if ptr { unsafe { let nb = nsnap.as_mut_ptr();
            acc = fnv(acc, (root_p(nb.add(x)) == root_p(nb.add(y))) as u64); acc = fnv(acc, (root_p(base.add(x)) == root_p(base.add(y))) as u64); } }
        else { acc = fnv(acc, (root_i(&snap, x) == root_i(&snap, y)) as u64); acc = fnv(acc, (root_i(&p, x) == root_i(&p, y)) as u64); }
    }
    println!("{}", acc);
    rsalloc::report();
}
