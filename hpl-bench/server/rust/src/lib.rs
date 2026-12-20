use std::collections::HashMap;

pub fn step(s: u64) -> u64 { s.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407) }
pub fn below(s: u64, n: u64) -> u64 { (s >> 33) % n }

pub fn gen_req(i: usize, s: &mut u64) -> String {
    use std::fmt::Write;
    *s = step(*s);
    let mut out = format!("{{\"id\":{},\"user\":\"u{}\",\"items\":[", i, below(*s, 1100));
    *s = step(*s);
    let k = 1 + below(*s, 6);
    for j in 0..k {
        *s = step(*s);
        let sku = below(*s, 2100);
        *s = step(*s);
        let q = 1 + below(*s, 5);
        if j != 0 { out.push(','); }
        write!(out, "{{\"sku\":\"s{}\",\"qty\":{}}}", sku, q).unwrap();
    }
    out.push_str("],\"tags\":[");
    *s = step(*s);
    let t = below(*s, 4);
    for j in 0..t {
        *s = step(*s);
        if j != 0 { out.push(','); }
        write!(out, "\"t{}\"", below(*s, 50)).unwrap();
    }
    *s = step(*s);
    let c = below(*s, 4);
    *s = step(*s);
    out.push_str("],\"coupon\":");
    if c == 0 { write!(out, "\"c{}\"", below(*s, 20)).unwrap(); } else { out.push_str("null"); }
    out.push('}');
    out
}

pub fn fnv(mut h: u64, s: &str) -> u64 {
    for b in s.bytes() { h = (h ^ b as u64).wrapping_mul(1099511628211); }
    h
}

pub struct User { pub name: String, pub tier: usize, pub credit: u64 }
pub struct World {
    pub users: HashMap<String, User>,
    pub prices: HashMap<String, u64>,
    pub coupons: HashMap<String, u64>,
    pub tiers: [&'static str; 4],
    pub tier_pct: [u64; 4],
}
pub fn mk_world() -> World {
    let mut users = HashMap::new();
    for i in 0..1000u64 {
        users.insert(format!("u{}", i), User { name: format!("u{}", i), tier: (i % 4) as usize, credit: 2000 + i * 7919 % 60000 });
    }
    let mut prices = HashMap::new();
    for k in 0..2000u64 { prices.insert(format!("s{}", k), 100 + k * 37 % 900); }
    let mut coupons = HashMap::new();
    for c in 0..20u64 { coupons.insert(format!("c{}", c), 1 + c * 7 % 12); }
    World { users, prices, coupons, tiers: ["basic", "silver", "gold", "platinum"], tier_pct: [0, 5, 10, 15] }
}
