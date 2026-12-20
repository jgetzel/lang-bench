use serde_json::{Map, Value};

pub fn is_digit(c: u8) -> bool {
    b'0' <= c && c <= b'9'
}

pub struct Decimal {
    pub negative: bool,
    pub digits: u64,
    pub exp: i32,
}

pub fn digits(s: &[u8], i: usize, v: u64) -> Option<(u64, usize)> {
    let mut v = v;
    let mut j = i;
    while j < s.len() {
        if !is_digit(s[j]) {
            return Some((v, j));
        }
        let d = (s[j] - b'0') as u64;
        if v > (u64::MAX - d) / 10 {
            return None;
        }
        v = v * 10 + d;
        j += 1;
    }
    Some((v, j))
}

pub fn field(s: &[u8], i: usize, lo: usize, hi: usize) -> Option<(u32, usize)> {
    match digits(s, i, 0) {
        Some((v, j)) => {
            if j - i < lo || j - i > hi || v > 9999 {
                None
            } else {
                Some((v as u32, j))
            }
        }
        None => None,
    }
}

pub fn byte(s: &[u8], i: usize, x: u8) -> Option<usize> {
    if i < s.len() && s[i] == x {
        Some(i + 1)
    } else {
        None
    }
}

pub fn spaces(s: &[u8], i: usize) -> Option<usize> {
    let mut j = i;
    while j < s.len() && s[j] == b' ' {
        j += 1;
    }
    if j == i {
        None
    } else {
        Some(j)
    }
}

pub fn lower(c: u8) -> u8 {
    if b'A' <= c && c <= b'Z' {
        c + 32
    } else {
        c
    }
}

pub fn either(s: &[u8], i: usize, x: u8, y: u8) -> bool {
    i < s.len() && (s[i] == x || s[i] == y)
}

pub fn sign(s: &[u8], i: usize) -> (bool, usize) {
    if either(s, i, b'+', b'-') {
        (s[i] == b'-', i + 1)
    } else {
        (false, i)
    }
}

pub fn some_digits(s: &[u8], i: usize, v: u64) -> Option<(u64, usize)> {
    match digits(s, i, v) {
        Some((w, j)) => {
            if j == i {
                None
            } else {
                Some((w, j))
            }
        }
        None => None,
    }
}

pub fn fraction(s: &[u8], i: usize, v: u64) -> Option<(u64, usize, i32)> {
    match byte(s, i, b'.') {
        None => Some((v, i, 0)),
        Some(j) => match some_digits(s, j, v) {
            Some((w, k)) => {
                if k - j > 10000 {
                    None
                } else {
                    Some((w, k, -((k - j) as i32)))
                }
            }
            None => None,
        },
    }
}

pub fn exponent(s: &[u8], i: usize) -> Option<(i32, usize)> {
    if !either(s, i, b'e', b'E') {
        return Some((0, i));
    }
    let (below, j) = sign(s, i + 1);
    match some_digits(s, j, 0) {
        Some((x, k)) => {
            if x > 10000 {
                None
            } else if below {
                Some((-(x as i32), k))
            } else {
                Some((x as i32, k))
            }
        }
        None => None,
    }
}

pub fn decimal(s: &[u8]) -> Option<Decimal> {
    let (negative, i) = sign(s, 0);
    let (v, i) = match some_digits(s, i, 0) { Some(r) => r, None => return None };
    let (v, i, f) = match fraction(s, i, v) { Some(r) => r, None => return None };
    let (e, i) = match exponent(s, i) { Some(r) => r, None => return None };
    if i != s.len() {
        return None;
    }
    Some(Decimal { negative, digits: v, exp: f + e })
}

pub fn leap(y: u32) -> bool {
    y % 4 == 0 && (y % 100 != 0 || y % 400 == 0)
}

pub fn month_days(y: u32, m: u32) -> u32 {
    if m == 2 {
        if leap(y) {
            29
        } else {
            28
        }
    } else if m == 4 || m == 6 || m == 9 || m == 11 {
        30
    } else {
        31
    }
}

pub fn valid(y: u32, m: u32, d: u32) -> bool {
    1 <= y && y <= 9999 && 1 <= m && m <= 12 && 1 <= d && d <= month_days(y, m)
}

pub fn day(y: u32, m: u32, d: u32) -> Option<u32> {
    if !valid(y, m, d) {
        return None;
    }
    let p = y - 1;
    let mut n = 365 * p + p / 4 - p / 100 + p / 400;
    let mut k = 1;
    while k < m {
        n += month_days(y, k);
        k += 1;
    }
    Some(n + d - 1)
}

pub fn ymd(s: &[u8]) -> Option<u32> {
    let (y, i) = match field(s, 0, 4, 4) { Some(r) => r, None => return None };
    let i = match byte(s, i, b'-') { Some(r) => r, None => return None };
    let (m, i) = match field(s, i, 2, 2) { Some(r) => r, None => return None };
    let i = match byte(s, i, b'-') { Some(r) => r, None => return None };
    let (d, i) = match field(s, i, 2, 2) { Some(r) => r, None => return None };
    if i != s.len() {
        return None;
    }
    day(y, m, d)
}

pub fn meridiem(s: &[u8], i: usize) -> Option<u32> {
    if i >= s.len() || s.len() - i != 2 || lower(s[i + 1]) != b'm' {
        return None;
    }
    let p = lower(s[i]);
    if p == b'a' {
        Some(0)
    } else if p == b'p' {
        Some(12)
    } else {
        None
    }
}

pub fn clock12(s: &[u8], i: usize) -> Option<u32> {
    let (h, i) = match field(s, i, 1, 2) { Some(r) => r, None => return None };
    let i = match byte(s, i, b':') { Some(r) => r, None => return None };
    let (m, i) = match field(s, i, 2, 2) { Some(r) => r, None => return None };
    let i = match spaces(s, i) { Some(r) => r, None => return None };
    let p = match meridiem(s, i) { Some(r) => r, None => return None };
    if h < 1 || h > 12 || m > 59 {
        None
    } else {
        Some((h % 12 + p) * 60 + m)
    }
}

fn shown(x: &Decimal) -> String {
    let d = x.digits.to_string();
    let body = if x.exp >= 0 {
        format!("{}{}.0", d, "0".repeat(x.exp as usize))
    } else {
        let k = (-x.exp) as usize;
        if d.len() > k {
            format!("{}.{}", &d[..d.len() - k], &d[d.len() - k..])
        } else {
            format!("0.{}{}", "0".repeat(k - d.len()), d)
        }
    };
    if x.negative { format!("-{}", body) } else { body }
}

fn positive(x: Decimal) -> Option<Decimal> {
    if x.digits > 0 && !x.negative { Some(x) } else { None }
}

fn non_negative(x: Decimal) -> Option<Decimal> {
    if x.digits == 0 || !x.negative { Some(x) } else { None }
}

pub struct Eaten {
    pub eaten_at: (u32, u32),
    pub name: String,
    pub qty: Decimal,
    pub unit: String,
    pub unit_g: Option<Decimal>,
    pub kcal: Option<Decimal>,
    pub protein_g: Option<Decimal>,
    pub carbs_g: Option<Decimal>,
    pub fat_g: Option<Decimal>,
    pub one_off: Option<bool>,
    pub exported: Option<Value>,
}

fn bounded<T>(f: impl FnOnce(Decimal) -> Option<T>, k: &str, row: &str, x: Decimal) -> Result<T, String> {
    let s = shown(&x);
    f(x).ok_or_else(|| format!("{k} can't be {} ({row})", s))
}

type Cols = Vec<(String, String)>;

fn csv_rows(bytes: &[u8]) -> Option<Vec<Vec<String>>> {
    let b = bytes.strip_prefix(b"\xEF\xBB\xBF").unwrap_or(bytes);
    csv::ReaderBuilder::new()
        .has_headers(false)
        .flexible(true)
        .from_reader(b)
        .records()
        .map(|r| r.ok().map(|r| r.iter().map(String::from).collect()))
        .collect()
}

fn starts(header: &[String], want: &[&str]) -> bool {
    header.len() >= want.len() && header.iter().zip(want).all(|(h, w)| h == w)
}

fn zipped(header: &[String], row: &[String]) -> Cols {
    header.iter().cloned().zip(row.iter().cloned()).collect()
}

fn col<'a>(cols: &'a Cols, k: &str) -> &'a str {
    cols.iter().find(|(h, _)| h == k).map_or("", |(_, v)| v.trim())
}

fn exported(pairs: impl IntoIterator<Item = (String, String)>) -> Value {
    let mut m = Map::new();
    for (k, v) in pairs {
        if !v.is_empty() {
            m.insert(k, Value::String(v));
        }
    }
    Value::Object(m)
}

struct Line<'a> {
    cols: &'a Cols,
    row: String,
}

impl Line<'_> {
    fn col(&self, k: &str) -> &str {
        col(self.cols, k)
    }

    fn number(&self, k: &str) -> Result<Option<Decimal>, String> {
        let t: String = self.col(k).into();
        if t.is_empty() {
            return Ok(None);
        }
        decimal(t.as_bytes()).map(Some).ok_or_else(|| format!("{k} isn't a number: {t}"))
    }

    fn within<T>(&self, f: fn(Decimal) -> Option<T>, k: &str) -> Result<Option<T>, String> {
        self.number(k)?.map(|x| bounded(f, k, &self.row, x)).transpose()
    }

    fn macros(&self, ks: [&str; 4]) -> Result<[Option<Decimal>; 4], String> {
        Ok([self.within(non_negative, ks[0])?, self.within(non_negative, ks[1])?, self.within(non_negative, ks[2])?, self.within(non_negative, ks[3])?])
    }
}

fn macro_factor_log(bytes: &[u8]) -> Option<Result<Vec<Eaten>, String>> {
    let rows = csv_rows(bytes)?;
    let (header, rest) = rows.split_first()?;
    if !starts(header, &["Date", "Time", "Food Name", "Serving Size", "Serving Qty", "Serving Weight (g)"]) {
        return None;
    }
    Some(rest.iter().map(|r| macro_factor_entry(&zipped(header, r))).collect::<Result<_, _>>())
}

fn macro_factor_entry(cols: &Cols) -> Result<Eaten, String> {
    let l = Line { cols, row: format!("{} {}", col(cols, "Date"), col(cols, "Food Name")) };
    let eaten_at = match (ymd(l.col("Date").as_bytes()), clock12(l.col("Time").as_bytes(), 0)) {
        (Some(d), Some(t)) => (d, t),
        _ => return Err(format!("Can't read the date and time {} {}", l.col("Date"), l.col("Time"))),
    };
    let qty = match l.number("Serving Qty")? {
        None => return Err(format!("No Serving Qty on {}", l.row)),
        Some(x) => bounded(positive, "Serving Qty", &l.row, x)?,
    };
    let unit_g = l.within(positive, "Serving Weight (g)")?;
    let [kcal, protein_g, carbs_g, fat_g] = l.macros(["Calories (kcal)", "Protein (g)", "Carbs (g)", "Fat (g)"])?;
    Ok(Eaten {
        eaten_at,
        name: l.col("Food Name").into(),
        qty,
        unit: l.col("Serving Size").into(),
        unit_g,
        kcal,
        protein_g,
        carbs_g,
        fat_g,
        one_off: Some(l.col("Food Name") == "Quick Add"),
        exported: Some(exported(cols.iter().cloned())),
    })
}

struct Rng(u64);
impl Rng {
    fn below(&mut self, n: u64) -> u64 {
        self.0 = self.0.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        (self.0 >> 33) % n
    }
}

const NAMES: [&str; 8] = ["Quick Add", "Chicken, grilled", "Crème brûlée", "6\" sub, turkey", "Oats", "Greek yogurt 2%", "Banana", "Rice, white, cooked"];
const UNITS: [&str; 5] = ["g", "1 cup", "serving", "1 medium (118g)", "oz"];
const NUMBERS: [&str; 10] = ["0", "1", "0.5", "2.25", "1e1", "35.5", "100", "12.75", "250", "3.0"];

fn cell(out: &mut String, s: &str) {
    if s.contains(',') || s.contains('"') {
        out.push('"');
        out.push_str(&s.replace('"', "\"\""));
        out.push('"');
    } else {
        out.push_str(s);
    }
}

fn number(r: &mut Rng) -> String {
    match r.below(12) {
        0 => String::new(),
        k => NUMBERS[(k - 1) as usize % 10].to_string(),
    }
}

fn export(r: &mut Rng, rows: u64) -> Vec<u8> {
    let mut out = String::from("\u{feff}Date,Time,Food Name,Serving Size,Serving Qty,Serving Weight (g),Calories (kcal),Protein (g),Carbs (g),Fat (g)\n");
    for _ in 0..rows {
        let bad = r.below(2000);
        let date = format!("2024-{:02}-{:02}", 1 + r.below(12), 1 + r.below(28));
        let time = if bad == 1 { "13:05 PM".to_string() } else { format!("{}:{:02} {}", 1 + r.below(12), r.below(60), if r.below(2) == 0 { "AM" } else { "PM" }) };
        let qty = if bad == 2 { "-1".to_string() } else if bad == 3 { "1,5".to_string() } else { format!("{}", ["1", "0.5", "2", "1.25", "3"][r.below(5) as usize]) };
        let weight = match r.below(4) { 0 => String::new(), k => ["100", "35.5", "1e2"][(k - 1) as usize].to_string() };
        let mut cells = vec![date, time, NAMES[r.below(8) as usize].to_string(), UNITS[r.below(5) as usize].to_string(), qty, weight];
        for _ in 0..4 {
            cells.push(number(r));
        }
        for (i, c) in cells.iter().enumerate() {
            if i > 0 {
                out.push(',');
            }
            cell(&mut out, c);
        }
        out.push('\n');
    }
    out.into_bytes()
}

fn fnv1a(h: u64, bytes: &[u8]) -> u64 {
    let mut h = h;
    for &b in bytes {
        h ^= b as u64;
        h = h.wrapping_mul(0x100000001b3);
    }
    h
}

fn dec(h: u64, x: &Option<Decimal>) -> u64 {
    match x {
        None => h.wrapping_mul(3),
        Some(d) => fnv1a(h, shown(d).as_bytes()),
    }
}

fn main() {
    let n: u64 = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(100);
    let mut r = Rng(11);
    let (mut ok, mut failed, mut rows, mut days, mut minutes, mut one_off) = (0u64, 0u64, 0u64, 0u64, 0u64, 0u64);
    let (mut h, mut errs) = (0xcbf29ce484222325u64, 0xcbf29ce484222325u64);
    for _ in 0..n {
        let bytes = export(&mut r, 200);
        match macro_factor_log(&bytes) {
            None => failed += 1000,
            Some(Err(e)) => {
                failed += 1;
                if std::env::var("SHOW").is_ok() { eprintln!("{}", e); }
                errs = fnv1a(errs, e.as_bytes());
            }
            Some(Ok(es)) => {
                ok += 1;
                for e in &es {
                    rows += 1;
                    days += e.eaten_at.0 as u64;
                    minutes += e.eaten_at.1 as u64;
                    one_off += e.one_off.unwrap_or(false) as u64;
                    h = fnv1a(h, e.name.as_bytes());
                    h = fnv1a(h, e.unit.as_bytes());
                    h = dec(h, &Some(Decimal { negative: e.qty.negative, digits: e.qty.digits, exp: e.qty.exp }));
                    for x in [&e.unit_g, &e.kcal, &e.protein_g, &e.carbs_g, &e.fat_g] {
                        h = dec(h, x);
                    }
                    h = fnv1a(h, serde_json::to_string(e.exported.as_ref().unwrap()).unwrap().as_bytes());
                }
            }
        }
    }
    println!("exports={} ok={} failed={} rows={} days={} minutes={} one_off={} hash={} errors={}", n, ok, failed, rows, days, minutes, one_off, h, errs);
}
