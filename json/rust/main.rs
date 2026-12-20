// JSON parse and query: build the text of N coordinate records, parse it with a recursive-descent parser into a tree, then
// sum the coordinates, the name lengths and the node count. Same parser and data as ../c/main.c; errors are Results.
enum Json { Null, Bool(bool), Num(i64), Str(String), Arr(Vec<Json>), Obj(Vec<(String, Json)>) }
use Json::*;

struct Parser<'a> { input: &'a [u8], pos: usize }
type PR<T> = Result<T, String>;

impl<'a> Parser<'a> {
    fn peek(&self) -> Option<u8> { self.input.get(self.pos).copied() }
    fn fail<T>(&self, msg: &str) -> PR<T> { Err(format!("{msg} at offset {}", self.pos)) }

    fn skip_ws(&mut self) {
        while matches!(self.peek(), Some(b' ' | b'\n' | b'\t' | b'\r')) { self.pos += 1; }
    }

    fn expect(&mut self, c: u8) -> PR<()> {
        if self.peek() == Some(c) { self.pos += 1; Ok(()) } else { self.fail("unexpected character") }
    }

    fn keyword(&mut self, kw: &str, v: Json) -> PR<Json> {
        for c in kw.bytes() { self.expect(c)?; }
        Ok(v)
    }

    fn hex4(&mut self) -> PR<u32> {
        let mut v = 0;
        for _ in 0..4 {
            match self.peek().and_then(|c| (c as char).to_digit(16)) {
                Some(d) => { v = v * 16 + d; self.pos += 1; }
                None => return self.fail("bad hex digit"),
            }
        }
        Ok(v)
    }

    fn string(&mut self) -> PR<String> {
        self.expect(b'"')?;
        let mut acc = Vec::new();
        loop {
            let Some(c) = self.peek() else { return self.fail("unterminated string") };
            self.pos += 1;
            match c {
                b'"' => return String::from_utf8(acc).or_else(|_| self.fail("string is not UTF-8")),
                b'\\' => {
                    let e = self.peek();
                    self.pos += 1;
                    match e {
                        Some(b'n') => acc.push(b'\n'),
                        Some(b't') => acc.push(b'\t'),
                        Some(b'r') => acc.push(b'\r'),
                        Some(c @ (b'"' | b'\\' | b'/')) => acc.push(c),
                        Some(b'u') => {
                            let ch = char::from_u32(self.hex4()?).unwrap_or('\u{fffd}');
                            acc.extend_from_slice(ch.encode_utf8(&mut [0; 4]).as_bytes());
                        }
                        _ => return self.fail("bad escape"),
                    }
                }
                c => acc.push(c),
            }
        }
    }

    fn number(&mut self) -> PR<Json> {
        let neg = self.peek() == Some(b'-');
        if neg { self.pos += 1; }
        let (mut v, mut n) = (0i64, 0);
        while let Some(c @ b'0'..=b'9') = self.peek() {
            v = v * 10 + (c - b'0') as i64;
            n += 1;
            self.pos += 1;
        }
        if n == 0 { return self.fail("expected digits"); }
        Ok(Num(if neg { -v } else { v }))
    }

    fn array(&mut self) -> PR<Json> {
        let mut acc = Vec::new();
        loop {
            self.skip_ws();
            if self.peek() == Some(b']') { self.pos += 1; return Ok(Arr(acc)); }
            acc.push(self.value()?);
            self.skip_ws();
            match self.peek() {
                Some(b',') => self.pos += 1,
                Some(b']') => {}
                _ => return self.fail("expected ',' or ']'"),
            }
        }
    }

    fn object(&mut self) -> PR<Json> {
        let mut acc = Vec::new();
        loop {
            self.skip_ws();
            if self.peek() == Some(b'}') { self.pos += 1; return Ok(Obj(acc)); }
            let k = self.string()?;
            self.skip_ws();
            self.expect(b':')?;
            acc.push((k, self.value()?));
            self.skip_ws();
            match self.peek() {
                Some(b',') => self.pos += 1,
                Some(b'}') => {}
                _ => return self.fail("expected ',' or '}'"),
            }
        }
    }

    fn value(&mut self) -> PR<Json> {
        self.skip_ws();
        match self.peek() {
            None => self.fail("unexpected end of input"),
            Some(b'n') => self.keyword("null", Null),
            Some(b't') => self.keyword("true", Bool(true)),
            Some(b'f') => self.keyword("false", Bool(false)),
            Some(b'"') => Ok(Str(self.string()?)),
            Some(b'[') => { self.pos += 1; self.array() }
            Some(b'{') => { self.pos += 1; self.object() }
            Some(b'-' | b'0'..=b'9') => self.number(),
            Some(_) => self.fail("unexpected character"),
        }
    }
}

fn parse(s: &str) -> PR<Json> {
    let mut p = Parser { input: s.as_bytes(), pos: 0 };
    let v = p.value()?;
    p.skip_ws();
    if p.peek().is_some() { return p.fail("trailing input"); }
    Ok(v)
}

fn get<'a>(j: &'a Json, key: &str) -> PR<&'a Json> {
    if let Obj(kvs) = j {
        if let Some((_, v)) = kvs.iter().find(|(k, _)| k == key) { return Ok(v); }
    }
    Err(format!("no key {key}"))
}

fn count(j: &Json) -> usize {
    match j {
        Arr(xs) => 1 + xs.iter().map(count).sum::<usize>(),
        Obj(kvs) => 1 + kvs.iter().map(|(_, x)| count(x)).sum::<usize>(),
        _ => 1,
    }
}

fn generate(n: usize) -> String {
    use std::fmt::Write;
    let mut rng: u64 = 42;
    let mut next = || { rng = rng.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407); (rng >> 33) as i64 };
    let mut s = String::from("{\"coordinates\":[");
    for i in 0..n {
        let (x, y, z, k) = (next() % 200000 - 100000, next() % 200000 - 100000, next() % 200000 - 100000, next() % 1000);
        write!(s, "{}\n  {{\"x\": {x}, \"y\": {y}, \"z\": {z}, \"name\": \"n{k}\\t\\\"q\\\"\", \"opts\": {{\"1\": [1, true, null]}}}}",
               if i > 0 { "," } else { "" }).unwrap();
    }
    s + "\n], \"info\": \"some info\"}"
}

fn run(n: usize) -> PR<String> {
    let root = parse(&generate(n))?;
    let Arr(coords) = get(&root, "coordinates")? else { return Err("coordinates is not an array".into()) };
    let (mut sx, mut sy, mut sz, mut names) = (0, 0, 0, 0);
    for c in coords {
        match (get(c, "x")?, get(c, "y")?, get(c, "z")?, get(c, "name")?) {
            (Num(x), Num(y), Num(z), Str(name)) => { sx += x; sy += y; sz += z; names += name.len(); }
            _ => return Err("bad record".into()),
        }
    }
    Ok(format!("{n} {sx} {sy} {sz} {names} {}", count(&root)))
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(1000);
    match run(n) {
        Ok(line) => println!("{line}"),
        Err(e) => { eprintln!("error: {e}"); std::process::exit(1); }
    }
}
