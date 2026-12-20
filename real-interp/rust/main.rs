// Rust port of ../lean/Interp.lean: same lexer, precedence-climbing parser and tree-walking evaluator (string operators,
// environments passed by value and merged back after blocks), same program text, same step counts and output.
use std::collections::HashMap;
use std::rc::Rc;

#[derive(Clone, PartialEq)]
enum Tok {
    Num(i64),
    Id(String),
    Kw(String),
    Sym(String),
    Eof,
}

impl Tok {
    // Lean's derived `Repr`.
    fn repr(&self) -> String {
        match self {
            Tok::Num(n) => format!("Tok.num {n}"),
            Tok::Id(s) => format!("Tok.id {s:?}"),
            Tok::Kw(s) => format!("Tok.kw {s:?}"),
            Tok::Sym(s) => format!("Tok.sym {s:?}"),
            Tok::Eof => "Tok.eof".to_string(),
        }
    }
}

const KEYWORDS: [&str; 7] = ["let", "if", "else", "while", "fn", "return", "print"];

fn lex(s: &str) -> Result<Vec<Tok>, String> {
    let cs: Vec<char> = s.chars().collect();
    let mut acc = Vec::new();
    let mut i = 0;
    while i < cs.len() {
        let c = cs[i];
        if c == ' ' || c == '\n' || c == '\t' {
            i += 1;
        } else if c == '#' {
            i += cs[i..].iter().position(|&c| c == '\n').unwrap_or(cs.len() - i);
        } else if c.is_ascii_digit() {
            let j = cs[i..].iter().position(|c| !c.is_ascii_digit()).unwrap_or(cs.len() - i);
            let n = cs[i..i + j].iter().fold(0i64, |n, d| n * 10 + (*d as i64 - '0' as i64));
            acc.push(Tok::Num(n));
            i += j;
        } else if c.is_ascii_alphabetic() || c == '_' {
            let j = cs[i..].iter().position(|c| !(c.is_ascii_alphanumeric() || *c == '_')).unwrap_or(cs.len() - i);
            let s: String = cs[i..i + j].iter().collect();
            acc.push(if KEYWORDS.contains(&s.as_str()) { Tok::Kw(s) } else { Tok::Id(s) });
            i += j;
        } else {
            let two: String = if i + 1 < cs.len() { [c, cs[i + 1]].iter().collect() } else { String::new() };
            if ["==", "!=", "<=", ">=", "&&", "||"].contains(&two.as_str()) {
                acc.push(Tok::Sym(two));
                i += 2;
            } else if "+-*/%<>=(){}[];,!".contains(c) {
                acc.push(Tok::Sym(c.to_string()));
                i += 1;
            } else {
                return Err(format!("lex: unexpected '{c}' at {i}"));
            }
        }
    }
    acc.push(Tok::Eof);
    Ok(acc)
}

enum Expr {
    Lit(i64),
    Var(String),
    Bin(String, Box<Expr>, Box<Expr>),
    Neg(Box<Expr>),
    Not(Box<Expr>),
    Call(String, Vec<Expr>),
    Idx(Box<Expr>, Box<Expr>),
    Arr(Vec<Expr>),
}

enum Stmt {
    Let(String, Expr),
    Set(String, Expr),
    SetIdx(String, Expr, Expr),
    If(Expr, Vec<Stmt>, Vec<Stmt>),
    While(Expr, Vec<Stmt>),
    Ret(Expr),
    Print(Expr),
    Expr(Expr),
}

struct FnDef {
    params: Vec<String>,
    body: Vec<Stmt>,
}

struct Prog {
    fns: Vec<(String, FnDef)>,
    main: Vec<Stmt>,
}

struct Parser {
    toks: Vec<Tok>,
    i: usize,
}

type PR<T> = Result<T, String>;

fn prec(op: &str) -> u32 {
    match op {
        "||" => 1,
        "&&" => 2,
        "==" | "!=" => 3,
        "<" | ">" | "<=" | ">=" => 4,
        "+" | "-" => 5,
        "*" | "/" | "%" => 6,
        _ => 0,
    }
}

impl Parser {
    fn peek(&self) -> &Tok { self.toks.get(self.i).unwrap_or(&Tok::Eof) }
    fn is_sym(&self, s: &str) -> bool { matches!(self.peek(), Tok::Sym(x) if x == s) }
    fn is_kw(&self, s: &str) -> bool { matches!(self.peek(), Tok::Kw(x) if x == s) }
    fn next(&mut self) -> Tok {
        let t = self.peek().clone();
        self.i += 1;
        t
    }
    fn expect_sym(&mut self, c: &str) -> PR<()> {
        let t = self.next();
        if t != Tok::Sym(c.to_string()) {
            return Err(format!("parse: expected '{c}', got {}", t.repr()));
        }
        Ok(())
    }
    fn expect_id(&mut self) -> PR<String> {
        match self.next() {
            Tok::Id(s) => Ok(s),
            t => Err(format!("parse: expected identifier, got {}", t.repr())),
        }
    }

    fn atom(&mut self) -> PR<Expr> {
        match self.next() {
            Tok::Num(n) => Ok(Expr::Lit(n)),
            Tok::Sym(s) if s == "(" => {
                let e = self.expr(1)?;
                self.expect_sym(")")?;
                Ok(e)
            }
            Tok::Sym(s) if s == "-" => Ok(Expr::Neg(Box::new(self.atom()?))),
            Tok::Sym(s) if s == "!" => Ok(Expr::Not(Box::new(self.atom()?))),
            Tok::Sym(s) if s == "[" => Ok(Expr::Arr(self.list("]")?)),
            Tok::Id(x) => {
                if self.is_sym("(") {
                    self.next();
                    Ok(Expr::Call(x, self.list(")")?))
                } else {
                    self.postfix_idx(Expr::Var(x))
                }
            }
            t => Err(format!("parse: unexpected {}", t.repr())),
        }
    }

    fn postfix_idx(&mut self, mut e: Expr) -> PR<Expr> {
        while self.is_sym("[") {
            self.next();
            let i = self.expr(1)?;
            self.expect_sym("]")?;
            e = Expr::Idx(Box::new(e), Box::new(i));
        }
        Ok(e)
    }

    fn list(&mut self, close: &str) -> PR<Vec<Expr>> {
        if self.is_sym(close) {
            self.next();
            return Ok(vec![]);
        }
        let mut acc = Vec::new();
        loop {
            acc.push(self.expr(1)?);
            match self.next() {
                Tok::Sym(c) if c == "," => {}
                Tok::Sym(c) => {
                    return if c == close { Ok(acc) } else { Err(format!("parse: expected '{close}'")) };
                }
                _ => return Err("parse: bad list".to_string()),
            }
        }
    }

    fn expr(&mut self, min_prec: u32) -> PR<Expr> {
        let mut lhs = self.atom()?;
        loop {
            let op = match self.peek() {
                Tok::Sym(op) => op.clone(),
                _ => break,
            };
            let p = prec(&op);
            if p == 0 || p < min_prec {
                break;
            }
            self.next();
            let rhs = self.expr(p + 1)?;
            lhs = Expr::Bin(op, Box::new(lhs), Box::new(rhs));
        }
        Ok(lhs)
    }

    fn block(&mut self) -> PR<Vec<Stmt>> {
        self.expect_sym("{")?;
        let mut acc = Vec::new();
        while !self.is_sym("}") {
            acc.push(self.stmt()?);
        }
        self.next();
        Ok(acc)
    }

    fn expr_stmt(&mut self) -> PR<Stmt> {
        let e = self.expr(1)?;
        self.expect_sym(";")?;
        Ok(Stmt::Expr(e))
    }

    fn stmt(&mut self) -> PR<Stmt> {
        match self.peek().clone() {
            Tok::Kw(k) if k == "let" => {
                self.next();
                let x = self.expect_id()?;
                self.expect_sym("=")?;
                let e = self.expr(1)?;
                self.expect_sym(";")?;
                Ok(Stmt::Let(x, e))
            }
            Tok::Kw(k) if k == "print" => {
                self.next();
                let e = self.expr(1)?;
                self.expect_sym(";")?;
                Ok(Stmt::Print(e))
            }
            Tok::Kw(k) if k == "return" => {
                self.next();
                let e = self.expr(1)?;
                self.expect_sym(";")?;
                Ok(Stmt::Ret(e))
            }
            Tok::Kw(k) if k == "while" => {
                self.next();
                let c = self.expr(1)?;
                Ok(Stmt::While(c, self.block()?))
            }
            Tok::Kw(k) if k == "if" => {
                self.next();
                let c = self.expr(1)?;
                let t = self.block()?;
                if self.is_kw("else") {
                    self.next();
                    let e = if self.is_kw("if") { vec![self.stmt()?] } else { self.block()? };
                    Ok(Stmt::If(c, t, e))
                } else {
                    Ok(Stmt::If(c, t, vec![]))
                }
            }
            Tok::Id(x) => match self.toks.get(self.i + 1) {
                Some(Tok::Sym(s)) if s == "=" => {
                    self.next();
                    self.next();
                    let e = self.expr(1)?;
                    self.expect_sym(";")?;
                    Ok(Stmt::Set(x, e))
                }
                Some(Tok::Sym(s)) if s == "[" => {
                    let save = self.i;
                    self.next();
                    self.next();
                    let i = self.expr(1)?;
                    self.expect_sym("]")?;
                    if self.is_sym("=") {
                        self.next();
                        let e = self.expr(1)?;
                        self.expect_sym(";")?;
                        Ok(Stmt::SetIdx(x, i, e))
                    } else {
                        self.i = save;
                        self.expr_stmt()
                    }
                }
                _ => self.expr_stmt(),
            },
            _ => self.expr_stmt(),
        }
    }

    fn prog(&mut self) -> PR<Prog> {
        let mut fns = Vec::new();
        let mut main = Vec::new();
        loop {
            if *self.peek() == Tok::Eof {
                break;
            }
            if self.is_kw("fn") {
                self.next();
                let name = self.expect_id()?;
                self.expect_sym("(")?;
                let mut params = Vec::new();
                if !self.is_sym(")") {
                    loop {
                        params.push(self.expect_id()?);
                        if self.is_sym(",") {
                            self.next();
                        } else {
                            break;
                        }
                    }
                }
                self.expect_sym(")")?;
                fns.push((name, FnDef { params, body: self.block()? }));
            } else {
                main.push(self.stmt()?);
            }
        }
        Ok(Prog { fns, main })
    }
}

#[derive(Clone)]
enum Val {
    Int(i64),
    Arr(Rc<Vec<Val>>),
}

type Env = HashMap<String, Val>;

enum Flow {
    Next(Env),
    Ret(Val),
}

struct Machine {
    fns: HashMap<String, Rc<FnDef>>,
    out: Vec<String>,
    steps: u64,
}

fn as_int(v: Val) -> PR<i64> {
    match v {
        Val::Int(n) => Ok(n),
        Val::Arr(_) => Err("type error: expected int".to_string()),
    }
}

fn binop(op: &str, a: i64, b: i64) -> PR<i64> {
    Ok(match op {
        "+" => a + b,
        "-" => a - b,
        "*" => a * b,
        "/" => if b == 0 { return Err("division by zero".to_string()) } else { a.div_euclid(b) },
        "%" => if b == 0 { return Err("division by zero".to_string()) } else { a.rem_euclid(b) },
        "<" => (a < b) as i64,
        ">" => (a > b) as i64,
        "<=" => (a <= b) as i64,
        ">=" => (a >= b) as i64,
        "==" => (a == b) as i64,
        "!=" => (a != b) as i64,
        "&&" => (a != 0 && b != 0) as i64,
        "||" => (a != 0 || b != 0) as i64,
        _ => return Err(format!("unknown operator {op}")),
    })
}

// Block scoping: keep only the bindings that already existed outside, with their updated values.
fn merge(env: &mut Env, inner: Env) {
    for (k, v) in inner {
        if let Some(slot) = env.get_mut(&k) {
            *slot = v;
        }
    }
}

impl Machine {
    fn eval(&mut self, env: &Env, e: &Expr) -> PR<Val> {
        match e {
            Expr::Lit(n) => Ok(Val::Int(*n)),
            Expr::Var(x) => env.get(x).cloned().ok_or_else(|| format!("unbound variable {x}")),
            Expr::Neg(a) => Ok(Val::Int(-as_int(self.eval(env, a)?)?)),
            Expr::Not(a) => Ok(Val::Int((as_int(self.eval(env, a)?)? == 0) as i64)),
            Expr::Bin(op, a, b) => {
                self.steps += 1;
                let x = as_int(self.eval(env, a)?)?;
                let y = as_int(self.eval(env, b)?)?;
                Ok(Val::Int(binop(op, x, y)?))
            }
            Expr::Arr(xs) => Ok(Val::Arr(Rc::new(xs.iter().map(|x| self.eval(env, x)).collect::<PR<Vec<_>>>()?))),
            Expr::Idx(a, i) => match self.eval(env, a)? {
                Val::Arr(xs) => {
                    let k = as_int(self.eval(env, i)?)?;
                    match xs.get(k.max(0) as usize) {
                        Some(v) => if k < 0 { Err("negative index".to_string()) } else { Ok(v.clone()) },
                        None => Err(format!("index {k} out of bounds")),
                    }
                }
                _ => Err("type error: indexing an int".to_string()),
            },
            Expr::Call(f, args) if f == "len" && args.len() == 1 => match self.eval(env, &args[0])? {
                Val::Arr(xs) => Ok(Val::Int(xs.len() as i64)),
                _ => Err("len of int".to_string()),
            },
            Expr::Call(f, args) => {
                self.steps += 1;
                let fd = self.fns.get(f).cloned().ok_or_else(|| format!("unknown function {f}"))?;
                if fd.params.len() != args.len() {
                    return Err(format!("arity mismatch calling {f}"));
                }
                let vals = args.iter().map(|a| self.eval(env, a)).collect::<PR<Vec<_>>>()?;
                let env2: Env = fd.params.iter().cloned().zip(vals).collect();
                match self.exec(env2, &fd.body)? {
                    Flow::Ret(v) => Ok(v),
                    Flow::Next(_) => Ok(Val::Int(0)),
                }
            }
        }
    }

    fn exec(&mut self, mut env: Env, stmts: &[Stmt]) -> PR<Flow> {
        let mut i = 0;
        while i < stmts.len() {
            let s = &stmts[i];
            self.steps += 1;
            match s {
                Stmt::Let(x, e) | Stmt::Set(x, e) => {
                    let v = self.eval(&env, e)?;
                    env.insert(x.clone(), v);
                }
                Stmt::SetIdx(x, i, e) => {
                    let v = self.eval(&env, e)?;
                    let k = as_int(self.eval(&env, i)?)?.max(0) as usize;
                    match env.get_mut(x) {
                        Some(Val::Arr(xs)) => {
                            if k < xs.len() {
                                Rc::make_mut(xs)[k] = v;
                            } else {
                                return Err("index out of bounds".to_string());
                            }
                        }
                        _ => return Err(format!("{x} is not an array")),
                    }
                }
                Stmt::Print(e) => {
                    let s = match self.eval(&env, e)? {
                        Val::Int(n) => n.to_string(),
                        Val::Arr(xs) => format!("array({})", xs.len()),
                    };
                    self.out.push(s);
                }
                Stmt::Expr(e) => {
                    self.eval(&env, e)?;
                }
                Stmt::Ret(e) => return Ok(Flow::Ret(self.eval(&env, e)?)),
                Stmt::If(c, t, f) => {
                    let b = as_int(self.eval(&env, c)?)?;
                    match self.exec(env.clone(), if b != 0 { t } else { f })? {
                        Flow::Ret(v) => return Ok(Flow::Ret(v)),
                        Flow::Next(inner) => merge(&mut env, inner),
                    }
                }
                Stmt::While(c, body) => {
                    if as_int(self.eval(&env, c)?)? != 0 {
                        match self.exec(env.clone(), body)? {
                            Flow::Ret(v) => return Ok(Flow::Ret(v)),
                            Flow::Next(inner) => merge(&mut env, inner),
                        }
                        continue; // re-run this while statement (and its step) without advancing
                    }
                }
            }
            i += 1;
        }
        Ok(Flow::Next(env))
    }
}

fn run(src: &str) -> Result<(Vec<String>, u64), String> {
    let toks = lex(src)?;
    let p = Parser { toks, i: 0 }.prog()?;
    let mut fns = HashMap::new();
    for (k, f) in p.fns.into_iter().rev() {
        fns.insert(k, Rc::new(f));
    }
    let mut m = Machine { fns, out: Vec::new(), steps: 0 };
    m.exec(HashMap::new(), &p.main)?;
    Ok((m.out, m.steps))
}

const SIEVE: &str = "
fn sieve(n) {
  let marks = [];
  let i = 0;
  while i <= n { marks = marks; i = i + 1; }
  return n;
}
fn fib(n) { if n < 2 { return n; } return fib(n - 1) + fib(n - 2); }
fn collatz(n) {
  let steps = 0;
  while n != 1 {
    if n % 2 == 0 { n = n / 2; } else { n = 3 * n + 1; }
    steps = steps + 1;
  }
  return steps;
}
fn gcd(a, b) { while b != 0 { let t = a % b; a = b; b = t; } return a; }
fn sumsq(xs) {
  let i = 0; let s = 0;
  while i < len(xs) { s = s + xs[i] * xs[i]; i = i + 1; }
  return s;
}
fn bubble(xs) {
  let n = len(xs);
  let i = 0;
  while i < n {
    let j = 0;
    while j < n - 1 - i {
      if xs[j] > xs[j + 1] { let t = xs[j]; xs[j] = xs[j + 1]; xs[j + 1] = t; }
      j = j + 1;
    }
    i = i + 1;
  }
  return xs;
}
print fib(NFIB);
let c = 0; let m = 0; let k = 1;
while k <= NCOL { let s = collatz(k); if s > m { m = s; c = k; } k = k + 1; }
print c; print m;
print gcd(1071, 462);
let sorted = bubble([9, 3, 7, 1, 8, 2, 6, 5, 4, 0]);
print sumsq(sorted); print sorted[0]; print sorted[9];
let tot = 0; let q = 1;
while q <= NGCD { tot = tot + gcd(q * 7919, 104729 + q); q = q + 1; }
print tot;
";

fn main() {
    let n: u64 = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(1);
    let src = SIEVE.replace("NFIB", &(14 + n).to_string()).replace("NCOL", &(300 * n).to_string()).replace("NGCD", &(1000 * n).to_string());
    match run(&src) {
        Err(e) => {
            println!("error: {e}");
            std::process::exit(1);
        }
        Ok((out, steps)) => {
            for l in out {
                println!("{l}");
            }
            println!("steps={steps}");
        }
    }
    for bad in ["print 1 / 0;", "print x;", "let a = [1]; print a[3];", "print (1;", "fn f(a) { return a; } print f(1, 2);", "print 1 $ 2;"] {
        match run(bad) {
            Ok(_) => println!("unexpected ok"),
            Err(e) => println!("error: {e}"),
        }
    }
}
