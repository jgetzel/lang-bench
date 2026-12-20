// Rust port of ../lean/Regex.lean: same Brzozowski-derivative engine, same parser, same workload, same output.
// The Lean `fuel` parameters never bind on this workload and are omitted.

use std::rc::Rc;

#[derive(Clone, PartialEq)]
enum Re {
    Empty,
    Eps,
    Chr(char),
    Any,
    Cls(bool, Rc<Vec<(char, char)>>),
    Seq(Rc<Re>, Rc<Re>),
    Alt(Rc<Re>, Rc<Re>),
    Star(Rc<Re>),
}
use Re::*;

fn mk_seq(a: Re, b: Re) -> Re {
    match (a, b) {
        (Empty, _) | (_, Empty) => Empty,
        (Eps, r) | (r, Eps) => r,
        (a, b) => Seq(Rc::new(a), Rc::new(b)),
    }
}

fn rank(r: &Re) -> u32 {
    match r {
        Empty => 0,
        Eps => 1,
        Chr(_) => 2,
        Any => 3,
        Cls(..) => 4,
        Seq(..) => 5,
        Alt(..) => 6,
        Star(_) => 7,
    }
}

fn cmp(a: &Re, b: &Re) -> std::cmp::Ordering {
    match (a, b) {
        (Chr(a), Chr(b)) => a.cmp(b),
        _ => rank(a).cmp(&rank(b)),
    }
}

fn mk_alt(a: Re, b: Re) -> Re {
    match (a, b) {
        (Empty, r) | (r, Empty) => r,
        (a, b) => {
            if a == b {
                return a;
            }
            if let Alt(x, y) = &a {
                if **y == b || **x == b {
                    return a;
                }
                return Alt(Rc::new(a), Rc::new(b));
            }
            if cmp(&a, &b) == std::cmp::Ordering::Greater {
                Alt(Rc::new(b), Rc::new(a))
            } else {
                Alt(Rc::new(a), Rc::new(b))
            }
        }
    }
}

fn mk_star(r: Re) -> Re {
    match r {
        Star(r) => Star(r),
        Eps | Empty => Eps,
        r => Star(Rc::new(r)),
    }
}

fn in_class(neg: bool, ranges: &[(char, char)], c: char) -> bool {
    ranges.iter().any(|&(lo, hi)| lo <= c && c <= hi) != neg
}

fn nullable(r: &Re) -> bool {
    match r {
        Empty | Chr(_) | Any | Cls(..) => false,
        Eps | Star(_) => true,
        Seq(a, b) => nullable(a) && nullable(b),
        Alt(a, b) => nullable(a) || nullable(b),
    }
}

fn deriv(c: char, r: &Re) -> Re {
    match r {
        Empty | Eps => Empty,
        Chr(d) => if c == *d { Eps } else { Empty },
        Any => Eps,
        Cls(neg, rs) => if in_class(*neg, rs, c) { Eps } else { Empty },
        Seq(a, b) => {
            let d = mk_seq(deriv(c, a), (**b).clone());
            if nullable(a) { mk_alt(d, deriv(c, b)) } else { d }
        }
        Alt(a, b) => mk_alt(deriv(c, a), deriv(c, b)),
        Star(a) => mk_seq(deriv(c, a), r.clone()),
    }
}

fn matches_full(r: &Re, s: &[char]) -> bool {
    nullable(&s.iter().fold(r.clone(), |r, &c| deriv(c, &r)))
}

fn longest_at(r: &Re, s: &[char], i: usize) -> Option<usize> {
    let mut r = r.clone();
    let mut n = 0;
    let mut best = None;
    let mut p = i;
    loop {
        if nullable(&r) {
            best = Some(n);
        }
        if p >= s.len() || r == Empty {
            return best;
        }
        r = deriv(s[p], &r);
        p += 1;
        n += 1;
    }
}

fn find_all(r: &Re, s: &[char]) -> Vec<(usize, usize)> {
    let mut acc = Vec::new();
    let mut p = 0;
    while p < s.len() {
        match longest_at(r, s, p) {
            Some(n) if n > 0 => {
                acc.push((p, n));
                p += n;
            }
            _ => p += 1,
        }
    }
    acc
}

struct Parser {
    cs: Vec<char>,
    i: usize,
}

type PR<T> = Result<T, String>;

impl Parser {
    fn peek(&self) -> Option<char> { self.cs.get(self.i).copied() }
    fn bump(&mut self) { self.i += 1; }
    fn fail<T>(&self, m: &str) -> PR<T> { Err(format!("regex: {m} at {}", self.i)) }

    fn class(&mut self) -> PR<Re> {
        let neg = self.peek() == Some('^');
        if neg {
            self.bump();
        }
        let mut acc = Vec::new();
        for _ in 0..256 {
            match self.peek() {
                None => return self.fail("unterminated class"),
                Some(']') => {
                    self.bump();
                    return Ok(Cls(neg, Rc::new(acc)));
                }
                Some(lo) => {
                    self.bump();
                    let next = self.cs.get(self.i + 1).copied();
                    if self.cs.get(self.i) == Some(&'-') && next.is_some() && next != Some(']') {
                        acc.push((lo, next.unwrap()));
                        self.i += 2;
                    } else {
                        acc.push((lo, lo));
                    }
                }
            }
        }
        self.fail("class too long")
    }

    fn alt(&mut self) -> PR<Re> {
        let a = self.seq()?;
        if self.peek() == Some('|') {
            self.bump();
            let b = self.alt()?;
            Ok(mk_alt(a, b))
        } else {
            Ok(a)
        }
    }

    fn seq(&mut self) -> PR<Re> {
        match self.peek() {
            None | Some('|') | Some(')') => Ok(Eps),
            _ => {
                let a = self.rep()?;
                let b = self.seq()?;
                Ok(mk_seq(a, b))
            }
        }
    }

    fn rep(&mut self) -> PR<Re> {
        let mut a = self.atom()?;
        loop {
            match self.peek() {
                Some('*') => { self.bump(); a = mk_star(a); }
                Some('+') => { self.bump(); a = mk_seq(a.clone(), mk_star(a)); }
                Some('?') => { self.bump(); a = mk_alt(Eps, a); }
                _ => return Ok(a),
            }
        }
    }

    fn atom(&mut self) -> PR<Re> {
        match self.peek() {
            None => self.fail("unexpected end"),
            Some('(') => {
                self.bump();
                let r = self.alt()?;
                if self.peek() != Some(')') {
                    return self.fail("expected ')'");
                }
                self.bump();
                Ok(r)
            }
            Some('[') => { self.bump(); self.class() }
            Some('.') => { self.bump(); Ok(Any) }
            Some('\\') => {
                self.bump();
                match self.peek() {
                    Some('d') => { self.bump(); Ok(Cls(false, Rc::new(vec![('0', '9')]))) }
                    Some('w') => { self.bump(); Ok(Cls(false, Rc::new(vec![('a', 'z'), ('A', 'Z'), ('0', '9'), ('_', '_')]))) }
                    Some('s') => { self.bump(); Ok(Cls(false, Rc::new(vec![(' ', ' '), ('\t', '\t'), ('\n', '\n')]))) }
                    Some(c) => { self.bump(); Ok(Chr(c)) }
                    None => self.fail("dangling backslash"),
                }
            }
            Some(c) => {
                if c == '*' || c == '+' || c == '?' {
                    return self.fail(&format!("nothing to repeat '{c}'"));
                }
                self.bump();
                Ok(Chr(c))
            }
        }
    }
}

fn parse(src: &str) -> PR<Re> {
    let mut p = Parser { cs: src.chars().collect(), i: 0 };
    let r = p.alt()?;
    if p.peek().is_some() {
        return p.fail("unbalanced ')'");
    }
    Ok(r)
}

fn size(r: &Re) -> usize {
    match r {
        Seq(a, b) | Alt(a, b) => 1 + size(a) + size(b),
        Star(a) => 1 + size(a),
        _ => 1,
    }
}

const PATTERNS: [&str; 12] = [
    "a(b|c)*d", "[a-c]+x?", "(ab|ba)*", "[^ ]+@[a-z]+\\.com", "\\d\\d*-\\d+", "(a|b)*abb", "x.y.z", "(foo|bar|baz)+[0-9]",
    "[a-f0-9]+", "\\w+ \\w+", "((a?)*b)*c", "a*a*a*b",
];

fn gen_text(seed: u64, n: usize) -> Vec<char> {
    let alphabet: Vec<char> = "abcdefx yz.@-0123456789".chars().collect();
    let mut x = seed;
    (0..n)
        .map(|_| {
            x = x.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
            alphabet[(x >> 33) as usize % alphabet.len()]
        })
        .collect()
}

fn main() {
    let n: u64 = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(200);
    let mut h: u64 = 1469598103934665603;
    let (mut total, mut full, mut rejected) = (0, 0, 0);
    for src in PATTERNS {
        let r = match parse(src) {
            Err(e) => {
                println!("{e}");
                std::process::exit(1);
            }
            Ok(r) => r,
        };
        let mut m = 0;
        for k in 0..n {
            let t = gen_text(k + 17, 60);
            let ms = find_all(&r, &t);
            m += ms.len();
            for (i, l) in ms {
                h = (h ^ (i * 131 + l) as u64).wrapping_mul(1099511628211);
            }
            if matches_full(&r, &t[..6]) {
                full += 1;
            }
        }
        total += m;
        println!("{src}: size={} matches={m}", size(&r));
    }
    for bad in ["(ab", "a)", "*a", "[a-", "\\"] {
        match parse(bad) {
            Ok(_) => println!("accepted bad pattern {bad}"),
            Err(e) => {
                rejected += 1;
                println!("{e}");
            }
        }
    }
    println!("texts={n} matches={total} full={full} rejected={rejected} hash={h}");
}
