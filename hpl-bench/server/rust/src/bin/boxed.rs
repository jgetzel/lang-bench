use server::*;

enum J { Null, Bool(bool), Num(u64), Str(String), Arr(Vec<J>), Obj(Vec<(String, J)>) }

impl J {
    fn field(&self, k: &str) -> &J {
        static NULL: J = J::Null;
        if let J::Obj(kv) = self { for (a, v) in kv { if a == k { return v; } } }
        &NULL
    }
    fn as_num(&self) -> u64 { if let J::Num(n) = self { *n } else { 0 } }
    fn as_str(&self) -> &str { if let J::Str(s) = self { s } else { "" } }
    fn as_arr(&self) -> &[J] { if let J::Arr(a) = self { a } else { &[] } }
}

fn parse_str(b: &[u8], mut i: usize) -> (String, usize) {
    let mut s = String::new();
    while b[i] != b'"' { s.push(b[i] as char); i += 1; }
    (s, i + 1)
}
fn parse_val(b: &[u8], i: usize) -> (J, usize) {
    match b[i] {
        b'"' => { let (s, j) = parse_str(b, i + 1); (J::Str(s), j) }
        b'[' => {
            let mut i = i + 1; let mut a = Vec::new();
            if b[i] == b']' { return (J::Arr(a), i + 1); }
            loop { let (v, j) = parse_val(b, i); a.push(v); if b[j] == b',' { i = j + 1 } else { return (J::Arr(a), j + 1) } }
        }
        b'{' => {
            let mut i = i + 1; let mut a = Vec::new();
            if b[i] == b'}' { return (J::Obj(a), i + 1); }
            loop {
                let (k, j) = parse_str(b, i + 1);
                let (v, j) = parse_val(b, j + 1);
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
#[inline(never)] fn parse(text: &str) -> J { parse_val(text.as_bytes(), 0).0 }

#[inline(never)]
fn handle(w: &World, req: &J) -> J {
    let id = match req.field("id") { J::Num(n) => J::Num(*n), _ => J::Null };
    let Some(u) = w.users.get(req.field("user").as_str()) else {
        return J::Obj(vec![("id".into(), id), ("error".into(), J::Str("no_user".into()))]);
    };
    let coupon = match req.field("coupon") { J::Str(c) => *w.coupons.get(c.as_str()).unwrap_or(&0), _ => 0 };
    let pct = w.tier_pct[u.tier] + coupon;
    let (mut lines, mut unknown, mut subtotal) = (Vec::new(), Vec::new(), 0u64);
    for item in req.field("items").as_arr() {
        let sku = item.field("sku").as_str();
        let qty = item.field("qty").as_num();
        match w.prices.get(sku) {
            Some(&p) => {
                lines.push(J::Obj(vec![("sku".into(), J::Str(sku.into())), ("qty".into(), J::Num(qty)), ("unit".into(), J::Num(p)), ("total".into(), J::Num(p * qty))]));
                subtotal += p * qty;
            }
            None => unknown.push(J::Str(sku.into())),
        }
    }
    let discount = subtotal * pct / 100;
    let total = subtotal - discount;
    let status = if total <= u.credit { "ok" } else { "over_credit" };
    let tags = req.field("tags").as_arr().iter().map(|t| J::Str(format!("x:{}", t.as_str()))).collect();
    J::Obj(vec![("id".into(), id), ("user".into(), J::Str(u.name.clone())), ("tier".into(), J::Str(w.tiers[u.tier].into())),
        ("lines".into(), J::Arr(lines)), ("subtotal".into(), J::Num(subtotal)), ("discount".into(), J::Num(discount)),
        ("total".into(), J::Num(total)), ("status".into(), J::Str(status.into())), ("tags".into(), J::Arr(tags)), ("unknown".into(), J::Arr(unknown))])
}

fn render(j: &J, out: &mut String) {
    match j {
        J::Null => out.push_str("null"),
        J::Bool(b) => out.push_str(if *b { "true" } else { "false" }),
        J::Num(n) => out.push_str(&n.to_string()),
        J::Str(s) => { out.push('"'); out.push_str(s); out.push('"'); }
        J::Arr(a) => { out.push('['); for (i, v) in a.iter().enumerate() { if i > 0 { out.push(','); } render(v, out); } out.push(']'); }
        J::Obj(kv) => { out.push('{'); for (i, (k, v)) in kv.iter().enumerate() { if i > 0 { out.push(','); } out.push('"'); out.push_str(k); out.push_str("\":"); render(v, out); } out.push('}'); }
    }
}
#[inline(never)] fn render_top(j: &J) -> String { let mut s = String::new(); render(j, &mut s); s }

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|a| a.parse().ok()).unwrap_or(100000);
    let w = mk_world();
    let mut s = 7u64;
    let reqs: Vec<String> = (0..n).map(|i| gen_req(i, &mut s)).collect();
    let (mut acc, mut bin, mut bout) = (14695981039346656037u64, 0usize, 0usize);
    for text in &reqs {
        let req = parse(text);
        let resp = handle(&w, &req);
        let out = render_top(&resp);
        bin += text.len(); bout += out.len();
        acc = fnv(acc, &out);
    }
    println!("requests={} in={} out={} checksum={}", n, bin, bout, acc);
}
