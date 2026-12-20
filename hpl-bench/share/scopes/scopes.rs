#[path = "../rsalloc.rs"] mod rsalloc;
#[global_allocator] static A: rsalloc::Count = rsalloc::Count;
use std::rc::Rc;
enum Expr { Lit(u64), Var(u64), Add(Box<Expr>, Box<Expr>), Mul(Box<Expr>, Box<Expr>), Ifz(Box<Expr>, Box<Expr>, Box<Expr>), Let(u64, Box<Expr>, Box<Expr>), Call(Box<Expr>) }
use Expr::*;
struct Env { k: u64, v: u64, next: Option<Rc<Env>> }
type Scope = Option<Rc<Env>>;
fn fnv(h: u64, v: u64) -> u64 { (h ^ v).wrapping_mul(1099511628211) }
fn look(mut e: &Scope, k: u64) -> u64 { while let Some(n) = e { if n.k == k { return n.v; } e = &n.next; } 0 }
fn b(e: Expr) -> Box<Expr> { Box::new(e) }
fn eval(cap: &Scope, fbody: &Expr, env: &Scope, e: &Expr) -> u64 {
    match e {
        Lit(n) => *n,
        Var(k) => look(env, *k),
        Add(x, y) => eval(cap, fbody, env, x).wrapping_add(eval(cap, fbody, env, y)),
        Mul(x, y) => eval(cap, fbody, env, x).wrapping_mul(eval(cap, fbody, env, y)),
        Ifz(c, t, f) => if eval(cap, fbody, env, c) == 0 { eval(cap, fbody, env, t) } else { eval(cap, fbody, env, f) },
        Let(k, v, body) => { let n = Some(Rc::new(Env { k: *k, v: eval(cap, fbody, env, v), next: env.clone() })); eval(cap, fbody, &n, body) }
        Call(a) => { let n = Some(Rc::new(Env { k: 100, v: eval(cap, fbody, env, a), next: cap.clone() })); eval(cap, fbody, &n, fbody) }
    }
}
fn main() {
    let a: Vec<String> = std::env::args().collect();
    let (reps, depth): (u64, u64) = (a[2].parse().unwrap(), a[3].parse().unwrap());
    let fbody = Ifz(b(Var(100)), b(Var(0)), b(Let(101, b(Add(b(Var(1)), b(Mul(b(Var(100)), b(Var(5)))))),
        b(Add(b(Add(b(Var(101)), b(Var(20)))), b(Call(b(Add(b(Var(100)), b(Lit(u64::MAX)))))))))));
    let mut cap: Scope = None;
    for k in 0..24u64 { cap = Some(Rc::new(Env { k, v: k * 7 + 3, next: cap })); }
    let mut acc = 0u64;
    for r in 0..reps { acc = fnv(acc, eval(&cap, &fbody, &cap, &Call(b(Lit(depth + r % 5))))); }
    println!("{}", acc);
    rsalloc::report();
}
