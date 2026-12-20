// Rust port of ../lean/Csv.lean: same pipeline, same generated input, same output.
use std::collections::HashMap;

struct Rng(u64);
impl Rng {
    fn next(&mut self) -> u64 {
        self.0 = self.0.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        self.0 >> 33
    }
}

struct Row {
    region: String,
    product: String,
    qty: u64,
    cents: u64,
}

#[derive(Default, Clone, Copy)]
struct Agg {
    count: u64,
    qty: u64,
    cents: u64,
}

const REGIONS: [&str; 6] = ["north", "south", "east", "west", "central", "overseas"];
const PRODUCTS: [&str; 8] = ["widget", "gadget", "gizmo", "doohickey", "thingamajig", "whatsit", "sprocket", "flange"];

fn gen_csv(rows: usize, seed: u64) -> String {
    let mut r = Rng(seed);
    let mut out = String::from("region,product,qty,price\n");
    for _ in 0..rows {
        let a = r.next();
        let b = r.next();
        let c = r.next();
        let price = c % 100000;
        out += REGIONS[a as usize % REGIONS.len()];
        out += ",";
        out += PRODUCTS[b as usize % PRODUCTS.len()];
        out += ",";
        out += &(b % 20 + 1).to_string();
        out += ",";
        out += &(price / 100).to_string();
        out += ".";
        if price % 100 < 10 {
            out += "0";
        }
        out += &(price % 100).to_string();
        out += "\n";
    }
    out
}

// Lean's String.toNat?: non-empty, all ASCII digits.
fn to_nat(s: &str) -> Option<u64> {
    if s.is_empty() || !s.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }
    s.parse().ok()
}

fn parse_cents(s: &str) -> Option<u64> {
    let parts: Vec<&str> = s.split('.').collect();
    match parts[..] {
        [d] => to_nat(d).map(|d| d * 100),
        [d, c] => {
            let d = to_nat(d)?;
            let c2 = to_nat(c)?;
            if c.len() != 2 { None } else { Some(d * 100 + c2) }
        }
        _ => None,
    }
}

fn parse_row(line: &str) -> Result<Row, String> {
    let fs: Vec<&str> = line.split(',').collect();
    match fs[..] {
        [rg, pr, q, p] => match (to_nat(q), parse_cents(p)) {
            (Some(qty), Some(cents)) => Ok(Row { region: rg.to_string(), product: pr.to_string(), qty, cents }),
            _ => Err(format!("bad number in: {line}")),
        },
        _ => Err(format!("expected 4 fields, got {}: {line}", fs.len())),
    }
}

fn parse_csv(txt: &str) -> Result<Vec<Row>, String> {
    let mut rows = Vec::new();
    for line in txt.split('\n').skip(1) {
        if line.is_empty() {
            continue;
        }
        rows.push(parse_row(line)?);
    }
    Ok(rows)
}

fn aggregate(rows: &[Row]) -> HashMap<String, Agg> {
    let mut m: HashMap<String, Agg> = HashMap::new();
    for r in rows {
        let k = format!("{}/{}", r.region, r.product);
        let a = m.entry(k).or_default();
        a.count += 1;
        a.qty += r.qty;
        a.cents += r.qty * r.cents;
    }
    m
}

fn fmt_money(c: u64) -> String {
    format!("{}.{}{}", c / 100, if c % 100 < 10 { "0" } else { "" }, c % 100)
}

fn report(m: &HashMap<String, Agg>) -> Vec<String> {
    let mut items: Vec<(&String, &Agg)> = m.iter().collect();
    items.sort_unstable_by(|a, b| a.0.cmp(b.0));
    items
        .iter()
        .map(|(k, a)| format!("{k} n={} qty={} total={}", a.count, a.qty, fmt_money(a.cents)))
        .collect()
}

fn hash_str(h: u64, s: &str) -> u64 {
    s.chars().fold(h, |h, c| (h ^ c as u64).wrapping_mul(1099511628211))
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(100000);
    let txt = gen_csv(n, 99);
    match parse_csv(&txt) {
        Err(e) => {
            eprintln!("{e}");
            std::process::exit(1);
        }
        Ok(rows) => {
            let m = aggregate(&rows);
            let lines = report(&m);
            let mut h: u64 = 1469598103934665603;
            for l in &lines {
                h = hash_str(h, l);
            }
            let mut by_region: HashMap<&str, u64> = HashMap::new();
            for r in &rows {
                *by_region.entry(&r.region).or_default() += r.qty * r.cents;
            }
            let mut v: Vec<_> = by_region.into_iter().collect();
            v.sort_unstable_by(|a, b| a.0.cmp(b.0));
            for (k, x) in v {
                h = hash_str(h, &format!("{k}:{x}"));
            }
            println!("{} {} {}", h, rows.len(), lines.len());
        }
    }
}
