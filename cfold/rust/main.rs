// Constant folding: build an expression of depth N, reassociate it to the right, fold constants, evaluate before and after.
// Ported from Koka's test/bench/haskell/cfold.hs. The passes take the expression by value and rebuild it.
enum Expr { Var(i64), Val(i64), Add(Box<Expr>, Box<Expr>), Mul(Box<Expr>, Box<Expr>) }
use Expr::*;

fn mk_expr(n: i64, v: i64) -> Expr {
    if n == 0 {
        if v == 0 { Var(1) } else { Val(v) }
    } else {
        Add(Box::new(mk_expr(n - 1, v + 1)), Box::new(mk_expr(n - 1, (v - 1).max(0))))
    }
}

fn append_add(e1: Expr, e3: Expr) -> Expr {
    match e1 {
        Add(a, b) => Add(a, Box::new(append_add(*b, e3))),
        e1 => Add(Box::new(e1), Box::new(e3)),
    }
}

fn append_mul(e1: Expr, e3: Expr) -> Expr {
    match e1 {
        Mul(a, b) => Mul(a, Box::new(append_mul(*b, e3))),
        e1 => Mul(Box::new(e1), Box::new(e3)),
    }
}

fn reassoc(e: Expr) -> Expr {
    match e {
        Add(e1, e2) => append_add(reassoc(*e1), reassoc(*e2)),
        Mul(e1, e2) => append_mul(reassoc(*e1), reassoc(*e2)),
        e => e,
    }
}

fn as_val(e: &Expr) -> Option<i64> { if let Val(n) = e { Some(*n) } else { None } }

fn const_folding(e: Expr) -> Expr {
    match e {
        Add(e1, e2) => match (const_folding(*e1), const_folding(*e2)) {
            (Val(a), Val(b)) => Val(a + b),
            (Val(a), Add(e, b)) if as_val(&b).is_some() => Add(Box::new(Val(a + as_val(&b).unwrap())), e),
            (Val(a), Add(b, e)) if as_val(&b).is_some() => Add(Box::new(Val(a + as_val(&b).unwrap())), e),
            (e1, e2) => Add(Box::new(e1), Box::new(e2)),
        },
        Mul(e1, e2) => match (const_folding(*e1), const_folding(*e2)) {
            (Val(a), Val(b)) => Val(a * b),
            (Val(a), Mul(e, b)) if as_val(&b).is_some() => Mul(Box::new(Val(a * as_val(&b).unwrap())), e),
            (Val(a), Mul(b, e)) if as_val(&b).is_some() => Mul(Box::new(Val(a * as_val(&b).unwrap())), e),
            (e1, e2) => Mul(Box::new(e1), Box::new(e2)),
        },
        e => e,
    }
}

fn eval(e: &Expr) -> i64 {
    match e {
        Var(_) => 0,
        Val(v) => *v,
        Add(l, r) => eval(l) + eval(r),
        Mul(l, r) => eval(l) * eval(r),
    }
}

fn main() {
    let n: i64 = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(20);
    let e = mk_expr(n, 1);
    let v1 = eval(&e);
    let v2 = eval(&const_folding(reassoc(e)));
    println!("{} {}", v1, v2);
}
