use std::time::Instant;

fn heavy(mut x: f64) -> f64 {
    for _ in 0..64 { x = x * 1.0000001 + 0.5 / (1.0 + x * x); }
    x
}
fn fill(n: usize, seed: usize) -> Vec<f64> {
    (0..n * n).map(|i| ((i * 7 + seed) % 13) as f64 / 8.0).collect()
}
fn rows(n: usize, a: &[f64], b: &[f64], i0: usize, c: &mut [f64]) {
    for (r, crow) in c.chunks_mut(n).enumerate() {
        let i = i0 + r;
        for k in 0..n {
            let aik = a[i * n + k];
            for j in 0..n { crow[j] += aik * b[k * n + j]; }
        }
    }
}
fn par<F: Fn(usize, &mut [f64]) + Sync>(total: usize, unit: usize, threads: usize, out: &mut [f64], f: F) {
    if threads == 0 { f(0, out); return; }
    std::thread::scope(|s| {
        let mut rest = out;
        let mut lo = 0;
        for t in 0..threads {
            let hi = total * (t + 1) / threads;
            let (mine, r) = rest.split_at_mut((hi - lo) * unit);
            rest = r;
            let f = &f;
            let l = lo;
            s.spawn(move || f(l, mine));
            lo = hi;
        }
    });
}
fn main() {
    let args: Vec<String> = std::env::args().collect();
    let kind = args[1].as_str();
    let threads: usize = args[2].parse().unwrap();
    let (sum, ns);
    if kind == "matmul" {
        let n: usize = args.get(3).map_or(512, |s| s.parse().unwrap());
        let (a, b) = (fill(n, n + 1), fill(n, n + 2));
        let t0 = Instant::now();
        let mut c = vec![0.0f64; n * n];
        par(n, n, threads, &mut c, |i0, out| rows(n, &a, &b, i0, out));
        sum = c.iter().fold(0.0, |s, x| s + x);
        ns = t0.elapsed().as_nanos();
    } else {
        let n: usize = args.get(3).map_or(1048576, |s| s.parse().unwrap());
        let a: Vec<f64> = (0..n).map(|i| ((i * 7) % 13) as f64 / 8.0).collect();
        let t0 = Instant::now();
        let mut c = vec![0.0f64; n];
        par(n, 1, threads, &mut c, |i0, out| for (r, o) in out.iter_mut().enumerate() { *o = heavy(a[i0 + r]); });
        sum = c.iter().fold(0.0, |s, x| s + x);
        ns = t0.elapsed().as_nanos();
    }
    println!("{} {}", sum.to_bits(), ns);
}
