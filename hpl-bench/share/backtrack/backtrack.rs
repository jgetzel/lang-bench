#[path = "../rsalloc.rs"] mod rsalloc;
#[global_allocator] static A: rsalloc::Count = rsalloc::Count;
const PUZZLES: [&str; 2] = ["530070000600195000098000060800060003400803001700020006060000280000419005000080079", "800000000003600000070090200050007000000045700000100030001000068008500010090000400"];
const MULTS: [usize; 6] = [1, 2, 4, 5, 7, 8];
fn fnv(h: u64, v: u64) -> u64 { (h ^ v).wrapping_mul(1099511628211) }
fn ok(b: &[u8; 81], i: usize, d: u8) -> bool {
    let (r, c) = (i / 9, i % 9);
    for k in 0..9 { if b[r * 9 + k] == d || b[k * 9 + c] == d { return false; } }
    let (br, bc) = (r / 3 * 3, c / 3 * 3);
    for k in 0..9 { if b[(br + k / 3) * 9 + bc + k % 3] == d { return false; } }
    true
}
fn solve(b: &mut [u8; 81], nodes: &mut u64) -> bool {
    let Some(i) = b.iter().position(|&x| x == 0) else { return true };
    *nodes += 1;
    for d in 1..=9u8 { if ok(b, i, d) { b[i] = d; if solve(b, nodes) { return true; } b[i] = 0; } }
    false
}
fn main() {
    let a: Vec<String> = std::env::args().collect();
    let reps: usize = a[2].parse().unwrap();
    let mut acc = 0u64;
    for rep in 0..reps { for p in PUZZLES {
        let mut b = [0u8; 81];
        for (i, ch) in p.bytes().enumerate() { let d = (ch - b'0') as usize; b[i] = if d != 0 { (((d - 1) * MULTS[rep % 6] + rep) % 9 + 1) as u8 } else { 0 }; }
        let mut nodes = 0u64;
        let s = solve(&mut b, &mut nodes);
        acc = fnv(acc, nodes);
        if s { for x in b { acc = fnv(acc, x as u64); } } else { acc = fnv(acc, 0); }
    } }
    println!("{}", acc);
    rsalloc::report();
}
