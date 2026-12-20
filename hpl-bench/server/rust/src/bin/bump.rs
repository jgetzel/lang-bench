use bumpalo::collections::{String as BStr, Vec as BVec};
use bumpalo::Bump;
use server::*;

struct SyncJ(J<'static>);
unsafe impl Sync for SyncJ {}
enum J<'a> { Null, Bool(bool), Num(u64), Str(&'a str), Arr(BVec<'a, J<'a>>), Obj(BVec<'a, (&'a str, J<'a>)>) }

impl<'a> J<'a> {
    fn field(&self, k: &str) -> &J<'a> {
        static NULL: SyncJ = SyncJ(J::Null);
        if let J::Obj(kv) = self { for (a, v) in kv.iter() { if *a == k { return v; } } }
        unsafe { &*(&NULL.0 as *const J<'static> as *const J<'a>) }
    }
    fn as_num(&self) -> u64 { if let J::Num(n) = self { *n } else { 0 } }
    fn as_str(&self) -> &'a str { if let J::Str(s) = self { s } else { "" } }
    fn as_arr(&self) -> &[J<'a>] { if let J::Arr(a) = self { a } else { &[] } }
}

fn parse_str<'a>(bump: &'a Bump, b: &[u8], mut i: usize) -> (&'a str, usize) {
    let mut s = BStr::new_in(bump);
    while b[i] != b'"' { s.push(b[i] as char); i += 1; }
    (s.into_bump_str(), i + 1)
}
fn parse_val<'a>(bump: &'a Bump, b: &[u8], i: usize) -> (J<'a>, usize) {
    match b[i] {
        b'"' => { let (s, j) = parse_str(bump, b, i + 1); (J::Str(s), j) }
        b'[' => {
            let mut i = i + 1; let mut a = BVec::new_in(bump);
            if b[i] == b']' { return (J::Arr(a), i + 1); }
            loop { let (v, j) = parse_val(bump, b, i); a.push(v); if b[j] == b',' { i = j + 1 } else { return (J::Arr(a), j + 1) } }
        }
        b'{' => {
            let mut i = i + 1; let mut a = BVec::new_in(bump);
            if b[i] == b'}' { return (J::Obj(a), i + 1); }
            loop {
                let (k, j) = parse_str(bump, b, i + 1);
                let (v, j) = parse_val(bump, b, j + 1);
                a.push((k, v));
                if b[j] == b',' { i = j + 1 } else { return (J::Obj(a), j + 1) }
            }
        }
        b't' => (J::Bool(true), i + 4),
        b'f' => (J::Bool(false), i + 5),
        b'n' => (J::Null, i + 4),
        _ => { let (mut n, mut i) = (0u64, i); while b[i].is_ascii_digit() { n = n * 10 + (b[i] - 48) as u64; i += 1; } (J::Num(n), i) }
    }
}
#[inline(never)] fn parse<'a>(bump: &'a Bump, text: &str) -> J<'a> { parse_val(bump, text.as_bytes(), 0).0 }

fn bstr<'a>(bump: &'a Bump, s: &str) -> &'a str { bump.alloc_str(s) }

#[inline(never)]
fn handle<'a>(bump: &'a Bump, w: &World, req: &J<'a>) -> J<'a> {
    let id = match req.field("id") { J::Num(n) => J::Num(*n), _ => J::Null };
    let Some(u) = w.users.get(req.field("user").as_str()) else {
        let mut o = BVec::new_in(bump);
        o.push(("id", id)); o.push(("error", J::Str("no_user")));
        return J::Obj(o);
    };
    let coupon = match req.field("coupon") { J::Str(c) => *w.coupons.get(*c).unwrap_or(&0), _ => 0 };
    let pct = w.tier_pct[u.tier] + coupon;
    let (mut lines, mut unknown, mut subtotal) = (BVec::new_in(bump), BVec::new_in(bump), 0u64);
    for item in req.field("items").as_arr() {
        let sku = item.field("sku").as_str();
        let qty = item.field("qty").as_num();
        match w.prices.get(sku) {
            Some(&p) => {
                let mut o = BVec::with_capacity_in(4, bump);
                o.push(("sku", J::Str(bstr(bump, sku)))); o.push(("qty", J::Num(qty)));
                o.push(("unit", J::Num(p))); o.push(("total", J::Num(p * qty)));
                lines.push(J::Obj(o));
                subtotal += p * qty;
            }
            None => unknown.push(J::Str(bstr(bump, sku))),
        }
    }
    let discount = subtotal * pct / 100;
    let total = subtotal - discount;
    let status = if total <= u.credit { "ok" } else { "over_credit" };
    let mut tags = BVec::new_in(bump);
    for t in req.field("tags").as_arr() {
        let mut s = BStr::new_in(bump); s.push_str("x:"); s.push_str(t.as_str());
        tags.push(J::Str(s.into_bump_str()));
    }
    let mut o = BVec::with_capacity_in(10, bump);
    o.push(("id", id)); o.push(("user", J::Str(bstr(bump, &u.name)))); o.push(("tier", J::Str(w.tiers[u.tier])));
    o.push(("lines", J::Arr(lines))); o.push(("subtotal", J::Num(subtotal))); o.push(("discount", J::Num(discount)));
    o.push(("total", J::Num(total))); o.push(("status", J::Str(status))); o.push(("tags", J::Arr(tags))); o.push(("unknown", J::Arr(unknown)));
    J::Obj(o)
}

fn render(j: &J, out: &mut BStr) {
    match j {
        J::Null => out.push_str("null"),
        J::Bool(b) => out.push_str(if *b { "true" } else { "false" }),
        J::Num(n) => { use std::fmt::Write; write!(out, "{}", n).unwrap() }
        J::Str(s) => { out.push('"'); out.push_str(s); out.push('"'); }
        J::Arr(a) => { out.push('['); for (i, v) in a.iter().enumerate() { if i > 0 { out.push(','); } render(v, out); } out.push(']'); }
        J::Obj(kv) => { out.push('{'); for (i, (k, v)) in kv.iter().enumerate() { if i > 0 { out.push(','); } out.push('"'); out.push_str(k); out.push_str("\":"); render(v, out); } out.push('}'); }
    }
}
#[inline(never)] fn render_top<'a>(bump: &'a Bump, j: &J) -> BStr<'a> { let mut s = BStr::new_in(bump); render(j, &mut s); s }

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|a| a.parse().ok()).unwrap_or(100000);
    let w = mk_world();
    let mut s = 7u64;
    let reqs: Vec<String> = (0..n).map(|i| gen_req(i, &mut s)).collect();
    let (mut acc, mut bin, mut bout) = (14695981039346656037u64, 0usize, 0usize);
    let mut bump = Bump::new();
    for text in &reqs {
        {
            let req = parse(&bump, text);
            let resp = handle(&bump, &w, &req);
            let out = render_top(&bump, &resp);
            bin += text.len(); bout += out.len();
            acc = fnv(acc, &out);
        }
        bump.reset();
    }
    println!("requests={} in={} out={} checksum={}", n, bin, bout, acc);
}
