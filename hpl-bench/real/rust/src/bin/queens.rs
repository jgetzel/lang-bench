const P: u64 = 1000000007;

fn safe(qs: &[usize], c: usize) -> bool {
    qs.iter().zip(1..).all(|(&q, d)| q != c && q + d != c && c + d != q)
}

fn extend(n: usize, sols: Vec<Vec<usize>>) -> Vec<Vec<usize>> {
    sols.iter()
        .flat_map(|qs| {
            (0..n).filter(|&c| safe(qs, c)).map(|c| std::iter::once(c).chain(qs.iter().copied()).collect::<Vec<_>>())
        })
        .collect()
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(8);
    let sols = (0..n).fold(vec![vec![]], |s, _| extend(n, s));
    let cs = sols.iter().fold(0u64, |h, qs| (h * 31 + qs.iter().fold(0u64, |g, &q| (g * 7 + q as u64) % P)) % P);
    println!("{} {}", cs, sols.len());
}
