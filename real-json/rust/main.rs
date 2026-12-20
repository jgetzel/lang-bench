// Rust port of ../lean/Json.lean: same value type, parser, printers, queries, generated input and output.

#[derive(Clone, PartialEq)]
enum Json {
    Null,
    Bool(bool),
    Num(i64),
    Str(String),
    Arr(Vec<Json>),
    Obj(Vec<(String, Json)>),
}
use Json::*;

fn escape(s: &str) -> String {
    let mut out = String::new();
    for c in s.chars() {
        match c {
            '"' => out += "\\\"",
            '\\' => out += "\\\\",
            '\n' => out += "\\n",
            '\t' => out += "\\t",
            '\r' => out += "\\r",
            c if (c as u32) < 32 => out += &format!("\\u00{:x}{:x}", c as u32 / 16, c as u32 % 16),
            c => out.push(c),
        }
    }
    out
}

fn compress(j: &Json) -> String {
    match j {
        Null => "null".to_string(),
        Bool(true) => "true".to_string(),
        Bool(false) => "false".to_string(),
        Num(n) => n.to_string(),
        Str(s) => format!("\"{}\"", escape(s)),
        Arr(xs) => format!("[{}]", xs.iter().map(compress).collect::<Vec<_>>().join(",")),
        Obj(kvs) => format!(
            "{{{}}}",
            kvs.iter().map(|(k, v)| format!("\"{}\":{}", escape(k), compress(v))).collect::<Vec<_>>().join(",")
        ),
    }
}

fn indent_str(n: usize) -> String { " ".repeat(2 * n) }

fn pretty(j: &Json, depth: usize) -> String {
    match j {
        Arr(xs) if !xs.is_empty() => {
            let items: Vec<String> = xs.iter().map(|x| indent_str(depth + 1) + &pretty(x, depth + 1)).collect();
            format!("[\n{}\n{}]", items.join(",\n"), indent_str(depth))
        }
        Arr(_) => "[]".to_string(),
        Obj(kvs) if !kvs.is_empty() => {
            let items: Vec<String> = kvs
                .iter()
                .map(|(k, v)| format!("{}\"{}\": {}", indent_str(depth + 1), escape(k), pretty(v, depth + 1)))
                .collect();
            format!("{{\n{}\n{}}}", items.join(",\n"), indent_str(depth))
        }
        Obj(_) => "{}".to_string(),
        j => compress(j),
    }
}

struct Parser<'a> {
    input: &'a str,
    pos: usize,
}

type PR<T> = Result<T, String>;

impl<'a> Parser<'a> {
    fn peek(&self) -> Option<char> { self.input[self.pos..].chars().next() }
    fn advance(&mut self) { self.pos += self.peek().map_or(0, char::len_utf8); }
    fn fail<T>(&self, msg: &str) -> PR<T> { Err(format!("{msg} at offset {}", self.pos)) }

    fn skip_ws(&mut self) {
        while matches!(self.peek(), Some(' ' | '\n' | '\t' | '\r')) {
            self.advance();
        }
    }

    fn expect(&mut self, c: char) -> PR<()> {
        match self.peek() {
            Some(d) if c == d => { self.advance(); Ok(()) }
            Some(d) => self.fail(&format!("expected '{c}', found '{d}'")),
            None => self.fail(&format!("expected '{c}', found end of input")),
        }
    }

    fn keyword(&mut self, kw: &str, v: Json) -> PR<Json> {
        for c in kw.chars() {
            self.expect(c)?;
        }
        Ok(v)
    }

    fn hex4(&mut self) -> PR<u32> {
        let mut v = 0;
        for _ in 0..4 {
            match self.peek() {
                Some(c) => match c.to_digit(16) {
                    Some(d) => { v = v * 16 + d; self.advance(); }
                    None => return self.fail("bad hex digit"),
                },
                None => return self.fail("unterminated escape"),
            }
        }
        Ok(v)
    }

    fn string(&mut self) -> PR<String> {
        self.expect('"')?;
        let mut acc = String::new();
        loop {
            match self.peek() {
                None => return self.fail("unterminated string"),
                Some('"') => { self.advance(); return Ok(acc); }
                Some('\\') => {
                    self.advance();
                    match self.peek() {
                        Some('n') => { self.advance(); acc.push('\n'); }
                        Some('t') => { self.advance(); acc.push('\t'); }
                        Some('r') => { self.advance(); acc.push('\r'); }
                        Some('"') => { self.advance(); acc.push('"'); }
                        Some('\\') => { self.advance(); acc.push('\\'); }
                        Some('/') => { self.advance(); acc.push('/'); }
                        Some('u') => {
                            self.advance();
                            let v = self.hex4()?;
                            acc.push(char::from_u32(v).unwrap_or('\0'));
                        }
                        _ => return self.fail("bad escape"),
                    }
                }
                Some(c) => { self.advance(); acc.push(c); }
            }
        }
    }

    fn number(&mut self) -> PR<Json> {
        let neg = self.peek() == Some('-');
        if neg {
            self.advance();
        }
        let (mut v, mut n) = (0i64, 0);
        while let Some(d) = self.peek().and_then(|c| c.to_digit(10)) {
            self.advance();
            v = v * 10 + d as i64;
            n += 1;
        }
        if n == 0 {
            return self.fail("expected digits");
        }
        Ok(Num(if neg { -v } else { v }))
    }

    fn value(&mut self) -> PR<Json> {
        self.skip_ws();
        match self.peek() {
            None => self.fail("unexpected end of input"),
            Some('n') => self.keyword("null", Null),
            Some('t') => self.keyword("true", Bool(true)),
            Some('f') => self.keyword("false", Bool(false)),
            Some('"') => Ok(Str(self.string()?)),
            Some('[') => { self.advance(); self.array() }
            Some('{') => { self.advance(); self.object() }
            Some(c) => if c == '-' || c.is_ascii_digit() { self.number() } else { self.fail(&format!("unexpected '{c}'")) },
        }
    }

    fn array(&mut self) -> PR<Json> {
        let mut acc = Vec::new();
        loop {
            self.skip_ws();
            if self.peek() == Some(']') {
                self.advance();
                return Ok(Arr(acc));
            }
            let v = self.value()?;
            self.skip_ws();
            match self.peek() {
                Some(',') => { self.advance(); acc.push(v); }
                Some(']') => { self.advance(); acc.push(v); return Ok(Arr(acc)); }
                _ => return self.fail("expected ',' or ']'"),
            }
        }
    }

    fn object(&mut self) -> PR<Json> {
        let mut acc = Vec::new();
        loop {
            self.skip_ws();
            if self.peek() == Some('}') {
                self.advance();
                return Ok(Obj(acc));
            }
            let k = self.string()?;
            self.skip_ws();
            self.expect(':')?;
            let v = self.value()?;
            self.skip_ws();
            match self.peek() {
                Some(',') => { self.advance(); acc.push((k, v)); }
                Some('}') => { self.advance(); acc.push((k, v)); return Ok(Obj(acc)); }
                _ => return self.fail("expected ',' or '}'"),
            }
        }
    }
}

fn parse(s: &str) -> PR<Json> {
    let mut p = Parser { input: s, pos: 0 };
    let v = p.value()?;
    p.skip_ws();
    if p.peek().is_some() {
        return p.fail("trailing input");
    }
    Ok(v)
}

fn depth(j: &Json) -> usize {
    match j {
        Arr(xs) => 1 + xs.iter().map(depth).max().unwrap_or(0),
        Obj(kvs) => 1 + kvs.iter().map(|(_, x)| depth(x)).max().unwrap_or(0),
        _ => 0,
    }
}

fn count(j: &Json) -> usize {
    match j {
        Arr(xs) => 1 + xs.iter().map(count).sum::<usize>(),
        Obj(kvs) => 1 + kvs.iter().map(|(_, x)| count(x)).sum::<usize>(),
        _ => 1,
    }
}

fn sum_nums(j: &Json) -> i64 {
    match j {
        Num(n) => *n,
        Arr(xs) => xs.iter().map(sum_nums).sum(),
        Obj(kvs) => kvs.iter().map(|(_, x)| sum_nums(x)).sum(),
        _ => 0,
    }
}

fn sort_keys(j: &Json) -> Json {
    match j {
        Arr(xs) => Arr(xs.iter().map(sort_keys).collect()),
        Obj(kvs) => {
            let mut sorted: Vec<(String, Json)> = kvs.iter().map(|(k, v)| (k.clone(), sort_keys(v))).collect();
            sorted.sort_by(|a, b| a.0.cmp(&b.0));
            Obj(sorted)
        }
        j => j.clone(),
    }
}

struct Rng(u64);
impl Rng {
    fn next(&mut self) -> u64 {
        self.0 = self.0.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        self.0 >> 33
    }
}

const NAMES: [&str; 10] = ["id", "name", "tags", "pos", "meta", "items", "value", "kind", "note", "ok"];

fn gen_json(r: &mut Rng, fuel: u32) -> Json {
    let k = r.next();
    match if fuel == 0 { k % 4 } else { k % 7 } {
        0 => Null,
        1 => Bool(k / 7 % 2 == 0),
        2 => Num((r.next() % 200000) as i64 - 100000),
        3 => Str(format!("s{}\t\"q\"\n", r.next() % 1000)),
        4 | 5 => {
            let len = r.next() % 5;
            Arr((0..len).map(|_| gen_json(r, fuel - 1)).collect())
        }
        _ => {
            let n = r.next();
            let len = n % 5;
            Obj((0..len).map(|i| (format!("{}{}", NAMES[((i * 3 + n) % 10) as usize], i), gen_json(r, fuel - 1))).collect())
        }
    }
}

fn fnv(s: &str, h: u64) -> u64 {
    s.chars().fold(h, |h, c| (h ^ c as u64).wrapping_mul(1099511628211))
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(2000);
    let mut rng = Rng(42);
    let mut h: u64 = 14695981039346656037;
    let (mut total, mut bad) = (0, 0);
    let mut sample = String::new();
    for i in 0..n {
        let doc = gen_json(&mut rng, 5);
        let flat = compress(&doc);
        let pp = pretty(&doc, 0);
        match (parse(&flat), parse(&pp)) {
            (Ok(a), Ok(b)) => {
                if a != doc || b != doc {
                    bad += 1;
                }
                if compress(&sort_keys(&a)) != compress(&sort_keys(&b)) {
                    bad += 1;
                }
                total += count(&a) + depth(&a);
                h = fnv(&flat, h);
                h = fnv(&pp, h);
                h ^= sum_nums(&a).max(0) as u64;
            }
            _ => bad += 1,
        }
        if i == 3 {
            sample = pp;
        }
    }
    match parse("{\"a\": [1, 2 3], \"b\": 1}") {
        Ok(_) => println!("unexpected ok"),
        Err(e) => println!("error: {e}"),
    }
    println!("{sample}");
    println!("docs={n} nodes={total} bad={bad} hash={h}");
    std::process::exit(if bad == 0 { 0 } else { 1 });
}
