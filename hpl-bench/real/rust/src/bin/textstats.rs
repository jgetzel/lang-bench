const P: u64 = 1000000007;

fn lcg(s: u64) -> u64 {
    s.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407)
}

fn mk_word(s: u64) -> String {
    (0..(s >> 33) % 3 + 1).map(|i| (97 + ((s >> (8 * i + 40)) % 4) as u8) as char).collect()
}

fn gen_words(n: usize) -> Vec<String> {
    let mut s: u64 = 0x9E3779B97F4A7C15;
    let mut words: Vec<String> = (0..n)
        .map(|_| {
            s = lcg(s);
            mk_word(s)
        })
        .collect();
    words.reverse();
    words
}

fn str_hash(w: &str) -> u64 {
    w.bytes().fold(7, |h, c| (h * 31 + c as u64) % P)
}

fn before(a: &(String, u64), b: &(String, u64)) -> bool {
    a.1 > b.1 || (a.1 == b.1 && a.0 < b.0)
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(20000);
    let words = gen_words(n);
    let total: u64 = words.iter().map(|w| w.len() as u64).sum();
    let mut freq: Vec<(String, u64)> = Vec::new();
    for w in &words {
        match freq.iter_mut().find(|(v, _)| v == w) {
            Some(e) => e.1 += 1,
            None => freq.push((w.clone(), 1)),
        }
    }
    let mut sorted: Vec<(String, u64)> = Vec::new();
    for e in freq.iter().rev() {
        let at = sorted.iter().position(|x| before(e, x)).unwrap_or(sorted.len());
        sorted.insert(at, e.clone());
    }
    let top_hash = sorted.iter().take(5).fold(0, |h, (w, c)| (h * 131 + str_hash(w) * 7 + c) % P);
    let ascending = words.iter().zip(words.iter().skip(1)).filter(|(a, b)| a < b).count() as u64;
    let longest = words.iter().rev().fold("", |best, w| if w.len() > best.len() { w } else { best });
    let cs = (total * 1000003 + top_hash + ascending * 17 + str_hash(longest)) % P;
    println!("{} {}", cs, freq.len());
}
