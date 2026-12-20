use std::rc::Rc;
const P: u64 = 1000003;

fn lcg(s: u64) -> u64 {
    s.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407)
}

enum Expr {
    Num(u64),
    X,
    Add(E, E),
    Mul(E, E),
    Pow(E, u64),
}
type E = Rc<Expr>;
use Expr::*;

fn powmod(c: u64, k: u64) -> u64 {
    (0..k).fold(1, |acc, _| acc * c % P)
}

fn simp(e: &E) -> E {
    match &**e {
        Add(a, b) => {
            let (a, b) = (simp(a), simp(b));
            match (&*a, &*b) {
                (Num(0), _) => b,
                (_, Num(0)) => a,
                (Num(p), Num(q)) => E::new(Num((p + q) % P)),
                _ => E::new(Add(a, b)),
            }
        }
        Mul(a, b) => {
            let (a, b) = (simp(a), simp(b));
            match (&*a, &*b) {
                (Num(0), _) | (_, Num(0)) => E::new(Num(0)),
                (Num(1), _) => b,
                (_, Num(1)) => a,
                (Num(p), Num(q)) => E::new(Num(p * q % P)),
                _ => E::new(Mul(a, b)),
            }
        }
        Pow(e, k) => {
            let e = simp(e);
            match &*e {
                Num(c) => E::new(Num(powmod(*c, *k))),
                _ if *k == 0 => E::new(Num(1)),
                _ if *k == 1 => e,
                _ => E::new(Pow(e, *k)),
            }
        }
        _ => e.clone(),
    }
}

fn deriv(e: &E) -> E {
    E::new(match &**e {
        Num(_) => Num(0),
        X => Num(1),
        Add(a, b) => Add(deriv(a), deriv(b)),
        Mul(a, b) => Add(E::new(Mul(deriv(a), b.clone())), E::new(Mul(a.clone(), deriv(b)))),
        Pow(e, k) => Mul(E::new(Mul(E::new(Num(*k)), E::new(Pow(e.clone(), k.saturating_sub(1))))), deriv(e)),
    })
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

fn gen(d: u32, s: u64) -> (E, u64) {
    let s1 = lcg(s);
    if d == 0 {
        return if (s1 >> 33) % 3 == 0 { (E::new(Num((s1 >> 40) % 10)), s1) } else { (E::new(X), s1) };
    }
    match (s1 >> 33) % 4 {
        1 => {
            let (a, s2) = gen(d - 1, s1);
            let (b, s3) = gen(d - 1, s2);
            (E::new(Mul(a, b)), s3)
        }
        2 => {
            let (a, s2) = gen(d - 1, s1);
            (E::new(Pow(a, (s1 >> 40) % 4)), s2)
        }
        _ => {
            let (a, s2) = gen(d - 1, s1);
            let (b, s3) = gen(d - 1, s2);
            (E::new(Add(a, b)), s3)
        }
    }
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(2000);
    let (mut s, mut acc, mut tot) = (0x9E3779B97F4A7C15u64, 0u64, 0u64);
    for _ in 0..n {
        let (e, s2) = gen(5, s);
        s = s2;
        let d2 = simp(&deriv(&simp(&deriv(&e))));
        let v = eval(3, &d2).unwrap_or(0);
        acc = (acc * 31 + size(&d2) * 7 + v) % P;
        tot += size(&e);
    }
    println!("{} {}", acc, tot);
}
