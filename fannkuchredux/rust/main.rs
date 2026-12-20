// fannkuch-redux. Transliterated from the Benchmarks Game's plain C program fannkuchredux.gcc-8 (../c/main.c); the Game's Rust entries are parallel.
fn fannkuch(n: usize) -> (i32, i32) {
    let mut perm1: Vec<usize> = (0..n).collect();
    let mut perm = vec![0; n];
    let mut count = vec![0; n];
    let (mut flips, mut nperm, mut checksum) = (0, 0, 0);
    let mut r = n;
    while r > 0 {
        while r != 1 { count[r - 1] = r; r -= 1; }
        perm.copy_from_slice(&perm1);
        // Count flips and update max and checksum
        let mut f = 0;
        let mut k = perm[0];
        while k != 0 {
            let mut i = 0;
            while 2 * i < k {
                perm.swap(i, k - i);
                i += 1;
            }
            k = perm[0];
            f += 1;
        }
        if f > flips { flips = f; }
        if nperm & 1 == 0 { checksum += f; } else { checksum -= f; }
        // Use incremental change to generate another permutation
        loop {
            if r == n { return (checksum, flips); }
            let p0 = perm1[0];
            for i in 0..r { perm1[i] = perm1[i + 1]; }
            perm1[r] = p0;
            count[r] -= 1;
            if count[r] > 0 { break; }
            r += 1;
        }
        nperm += 1;
    }
    (checksum, flips)
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(7);
    let (checksum, flips) = fannkuch(n);
    println!("{}\nPfannkuchen({}) = {}", checksum, n, flips);
}
