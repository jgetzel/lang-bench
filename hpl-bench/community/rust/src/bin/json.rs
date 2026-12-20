use serde_json::Value;
fn lcg(x: u64) -> u64 { x.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407) }
const WORDS: [&str; 10] = ["alpha", "beta", "gamma", "delta", "eps\\\"ilon", "zeta\\n", "eta", "theta", "iota", "kappa"];
fn w(r: u64) -> &'static str { WORDS[((r >> 33) as usize) % WORDS.len()] }
fn record(i: usize, r: u64) -> (String, u64) {
    let (r1, r2) = (lcg(r), lcg(lcg(r)));
    let r3 = lcg(r2);
    let r4 = lcg(r3);
    let note = if r4 % 3 == 0 { "null".to_string() } else { format!("\"{} \\u00e9\\t{}\"", w(r1), w(r2)) };
    let s = format!(
        "{{\"name\":\"{}_{}\",\"id\":{},\"score\":{},\"neg\":-{},\"active\":{},\"tags\":[\"{}\",\"{}\",\"{}\"],\"addr\":{{\"zip\":\"{}\",\"city\":\"{}\",\"geo\":[{},{}]}},\"note\":{}}}",
        w(r1), i, i, (r2 >> 20) % 100000, (r3 >> 40) % 1000 + 1, if r3 % 2 == 0 { "true" } else { "false" },
        w(r2), w(r3), w(r4), (r4 >> 30) % 90000 + 10000, w(r4), r1 >> 50, r2 >> 50, note);
    (s, r4)
}
fn walk(v: &Value, a: &mut (u64, i64, u64)) {
    a.0 += 1;
    match v {
        Value::Number(n) => a.1 += n.as_i64().unwrap(),
        Value::String(s) => a.2 += s.len() as u64,
        Value::Array(xs) => xs.iter().for_each(|x| walk(x, a)),
        Value::Object(m) => m.iter().for_each(|(k, x)| { a.2 += k.len() as u64; walk(x, a) }),
        _ => {}
    }
}
fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(2000);
    let (mut r, mut text) = (42u64, String::from("["));
    for i in 0..n { let (s, r2) = record(i, r); r = r2; if i > 0 { text.push(','); } text.push_str(&s); }
    text.push(']');
    let j: Value = serde_json::from_str(&text).unwrap();
    let flat = serde_json::to_string(&j).unwrap().replace("\\t", "\\u0009");
    let pp = serde_json::to_string_pretty(&j).unwrap();
    let ok = serde_json::from_str::<Value>(&pp).map(|v| serde_json::to_string(&v).unwrap().replace("\\t", "\\u0009") == flat).unwrap_or(false);
    let mut a = (0, 0, 0);
    walk(&j, &mut a);
    let mut h: u64 = 14695981039346656037;
    for c in flat.chars() { h = (h ^ c as u64).wrapping_mul(1099511628211); }
    eprintln!("pretty-bytes={} roundtrip={}", pp.len(), ok);
    println!("records={} nodes={} ints={} strlen={} compact={} hash={}", n, a.0, a.1, a.2, flat.len(), h);
    std::process::exit(if ok { 0 } else { 1 });
}
