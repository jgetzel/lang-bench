const P: u64 = 1000003;

fn lcg(s: u64) -> u64 {
    s.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407)
}

enum Expr {
    Num(u64),
    X,
    Add(Box<Expr>, Box<Expr>),
    Mul(Box<Expr>, Box<Expr>),
    Pow(Box<Expr>, u64),
}
use Expr::*;

fn powmod(c: u64, k: u64) -> u64 {
    (0..k).fold(1, |acc, _| acc * c % P)
}

fn simp(e: Expr) -> Expr {
    match e {
        Add(a, b) => match (simp(*a), simp(*b)) {
            (Num(0), e) | (e, Num(0)) => e,
            (Num(p), Num(q)) => Num((p + q) % P),
            (a, b) => Add(Box::new(a), Box::new(b)),
        },
        Mul(a, b) => match (simp(*a), simp(*b)) {
            (Num(0), _) | (_, Num(0)) => Num(0),
            (Num(1), e) | (e, Num(1)) => e,
            (Num(p), Num(q)) => Num(p * q % P),
            (a, b) => Mul(Box::new(a), Box::new(b)),
        },
        Pow(e, k) => match simp(*e) {
            Num(c) => Num(powmod(c, k)),
            e if k == 0 => {
                drop(e);
                Num(1)
            }
            e if k == 1 => e,
            e => Pow(Box::new(e), k),
        },
        e => e,
    }
}

fn deriv(e: &Expr) -> Expr {
    match e {
        Num(_) => Num(0),
        X => Num(1),
        Add(a, b) => Add(Box::new(deriv(a)), Box::new(deriv(b))),
        Mul(a, b) => Add(
            Box::new(Mul(Box::new(deriv(a)), Box::new(clone(b)))),
            Box::new(Mul(Box::new(clone(a)), Box::new(deriv(b)))),
        ),
        Pow(e, k) => Mul(
            Box::new(Mul(Box::new(Num(*k)), Box::new(Pow(Box::new(clone(e)), k.saturating_sub(1))))),
            Box::new(deriv(e)),
        ),
    }
}

fn clone(e: &Expr) -> Expr {
    match e {
        Num(c) => Num(*c),
        X => X,
        Add(a, b) => Add(Box::new(clone(a)), Box::new(clone(b))),
        Mul(a, b) => Mul(Box::new(clone(a)), Box::new(clone(b))),
        Pow(e, k) => Pow(Box::new(clone(e)), *k),
    }
}

fn size(e: &Expr) -> u64 {
    match e {
        Add(a, b) | Mul(a, b) => size(a) + size(b) + 1,
        Pow(e, _) => size(e) + 1,
        _ => 1,
    }
}

fn eval(v: u64, e: &Expr) -> Option<u64> {
    match e {
        Num(c) => Some(*c),
        X => Some(v),
        Add(a, b) => Some((eval(v, a)? + eval(v, b)?) % P),
        Mul(a, b) => Some(eval(v, a)? * eval(v, b)? % P),
        Pow(e, k) => if *k > 8 { None } else { eval(v, e).map(|c| powmod(c, *k)) },
    }
}

fn gen(d: u32, s: u64) -> (Expr, u64) {
    let s1 = lcg(s);
    if d == 0 {
        return if (s1 >> 33) % 3 == 0 { (Num((s1 >> 40) % 10), s1) } else { (X, s1) };
    }
    match (s1 >> 33) % 4 {
        1 => {
            let (a, s2) = gen(d - 1, s1);
            let (b, s3) = gen(d - 1, s2);
            (Mul(Box::new(a), Box::new(b)), s3)
        }
        2 => {
            let (a, s2) = gen(d - 1, s1);
            (Pow(Box::new(a), (s1 >> 40) % 4), s2)
        }
        _ => {
            let (a, s2) = gen(d - 1, s1);
            let (b, s3) = gen(d - 1, s2);
            (Add(Box::new(a), Box::new(b)), s3)
        }
    }
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(2000);
    let (mut s, mut acc, mut tot) = (0x9E3779B97F4A7C15u64, 0u64, 0u64);
    for _ in 0..n {
        let (e, s2) = gen(5, s);
        s = s2;
        let d2 = simp(deriv(&simp(deriv(&e))));
        let v = eval(3, &d2).unwrap_or(0);
        acc = (acc * 31 + size(&d2) * 7 + v) % P;
        tot += size(&e);
    }
    println!("{} {}", acc, tot);
}
