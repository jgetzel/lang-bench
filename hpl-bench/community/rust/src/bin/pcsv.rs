fn lcg(x: u64) -> u64 { x.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407) }
const WORDS: [&str; 8] = ["alpha", "beta", "gamma", "delta", "epsilon", "zeta", "eta", "theta"];
fn w(r: u64) -> &'static str { WORDS[((r >> 33) as usize) % WORDS.len()] }
fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(20000);
    let (mut r, mut text) = (5u64, String::new());
    for i in 0..n {
        let (r1, r2) = (lcg(r), lcg(lcg(r)));
        let r3 = lcg(r2);
        text.push_str(&format!("{},{},{},\"{}, \"\"{}\"\"\",{},{}\n", i, w(r1), (r2 >> 20) % 100000, w(r2), w(r3), (r3 >> 40) % 1000, w(r3)));
        r = r3;
    }
    let mut rd = csv::ReaderBuilder::new().has_headers(false).from_reader(text.as_bytes());
    let (mut rows, mut fields, mut bytes, mut h) = (0u64, 0u64, 0u64, 14695981039346656037u64);
    for rec in rd.records() {
        let rec = rec.unwrap();
        rows += 1;
        for f in rec.iter() { fields += 1; bytes += f.len() as u64; for c in f.chars() { h = (h ^ c as u64).wrapping_mul(1099511628211); } }
    }
    println!("rows={} fields={} bytes={} hash={}", rows, fields, bytes, h);
}
