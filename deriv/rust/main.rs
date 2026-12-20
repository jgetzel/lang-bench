// Symbolic derivative. Ported from Koka's test/bench/haskell/deriv.hs; subterms are shared, so they are held by Rc.
use std::rc::Rc;
use Expr::*;

enum Expr {
    Val(i64),
    Var(String),
    Add(E, E),
    Mul(E, E),
    Pow(E, E),
    Ln(E),
}
type E = Rc<Expr>;

fn val(n: i64) -> E { Rc::new(Val(n)) }
fn as_val(e: &E) -> Option<i64> { if let Val(n) = **e { Some(n) } else { None } }

fn pown(a: i64, n: i64) -> i64 {
    match n {
        0 => 1,
        1 => a,
        _ => { let b = pown(a, n / 2); b * b * (if n % 2 == 0 { 1 } else { a }) }
    }
}

fn add(f: &E, g: &E) -> E {
    match (&**f, &**g) {
        (Val(n), Val(m)) => val(n + m),
        (Val(0), _) => g.clone(),
        (_, Val(0)) => f.clone(),
        (_, Val(_)) => add(g, f),
        (Val(n), Add(a, b)) if as_val(a).is_some() => add(&val(n + as_val(a).unwrap()), b),
        (_, Add(a, b)) if as_val(a).is_some() => add(a, &add(f, b)),
        (Add(a, b), _) => add(a, &add(b, g)),
        _ => Rc::new(Add(f.clone(), g.clone())),
    }
}

fn mul(f: &E, g: &E) -> E {
    match (&**f, &**g) {
        (Val(n), Val(m)) => val(n * m),
        (Val(0), _) => val(0),
        (_, Val(0)) => val(0),
        (Val(1), _) => g.clone(),
        (_, Val(1)) => f.clone(),
        (_, Val(_)) => mul(g, f),
        (Val(n), Mul(a, b)) if as_val(a).is_some() => mul(&val(n * as_val(a).unwrap()), b),
        (_, Mul(a, b)) if as_val(a).is_some() => mul(a, &mul(f, b)),
        (Mul(a, b), _) => mul(a, &mul(b, g)),
        _ => Rc::new(Mul(f.clone(), g.clone())),
    }
}

fn pow(f: &E, g: &E) -> E {
    match (&**f, &**g) {
        (Val(m), Val(n)) => val(pown(*m, *n)),
        (_, Val(0)) => val(1),
        (_, Val(1)) => f.clone(),
        (Val(0), _) => val(0),
        _ => Rc::new(Pow(f.clone(), g.clone())),
    }
}

fn ln(f: &E) -> E {
    match **f {
        Val(1) => val(0),
        _ => Rc::new(Ln(f.clone())),
    }
}

fn d(x: &str, e: &E) -> E {
    match &**e {
        Val(_) => val(0),
        Var(y) => val(if x == y { 1 } else { 0 }),
        Add(f, g) => add(&d(x, f), &d(x, g)),
        Mul(f, g) => add(&mul(f, &d(x, g)), &mul(g, &d(x, f))),
        Pow(f, g) => mul(&pow(f, g), &add(&mul(&mul(g, &d(x, f)), &pow(f, &val(-1))), &mul(&ln(f), &d(x, g)))),
        Ln(f) => mul(&d(x, f), &pow(f, &val(-1))),
    }
}

fn count(e: &E) -> i64 {
    match &**e {
        Val(_) | Var(_) => 1,
        Add(f, g) | Mul(f, g) | Pow(f, g) => count(f) + count(g),
        Ln(f) => count(f),
    }
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(10);
    let x: E = Rc::new(Var("x".to_string()));
    let mut f = pow(&x, &x);
    for i in 1..=n {
        f = d("x", &f);
        println!("{} count: {}", i, count(&f));
    }
}
