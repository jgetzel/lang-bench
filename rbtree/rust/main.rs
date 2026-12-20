// Red-black tree: N insertions, then a fold. The insertion of Koka's test/bench/haskell/rbtree.hs (ins, balance1, balance2)
// on an owned tree: the function takes the tree by value and relinks its boxes, one allocation per key.
#[derive(PartialEq, Clone, Copy)]
enum Color { Red, Black }
use Color::*;

struct Node { color: Color, left: Tree, key: i64, val: bool, right: Tree }
type Tree = Option<Box<Node>>;

fn is_red(t: &Tree) -> bool { matches!(t, Some(n) if n.color == Red) }

// p: a black node whose left child was taken out and came back from ins as n
fn balance1(mut p: Box<Node>, n: Tree) -> Tree {
    let mut n = n?;
    if is_red(&n.left) {
        n.left.as_mut().unwrap().color = Black;
        p.left = n.right.take();
        n.right = Some(p);
        n.color = Red;
        Some(n)
    } else if is_red(&n.right) {
        let mut b = n.right.take().unwrap();
        n.right = b.left.take();
        n.color = Black;
        p.left = b.right.take();
        b.left = Some(n);
        b.right = Some(p);
        b.color = Red;
        Some(b)
    } else {
        n.color = Red;
        p.left = Some(n);
        Some(p)
    }
}

// p: a black node whose right child was taken out and came back from ins as n
fn balance2(mut p: Box<Node>, n: Tree) -> Tree {
    let mut n = n?;
    if is_red(&n.left) {
        let mut a = n.left.take().unwrap();
        p.right = a.left.take();
        n.left = a.right.take();
        n.color = Black;
        a.left = Some(p);
        a.right = Some(n);
        a.color = Red;
        Some(a)
    } else if is_red(&n.right) {
        n.right.as_mut().unwrap().color = Black;
        p.right = n.left.take();
        n.left = Some(p);
        n.color = Red;
        Some(n)
    } else {
        n.color = Red;
        p.right = Some(n);
        Some(p)
    }
}

fn ins(t: Tree, kx: i64, vx: bool) -> Tree {
    let Some(mut t) = t else {
        return Some(Box::new(Node { color: Red, left: None, key: kx, val: vx, right: None }));
    };
    if kx < t.key {
        let balance = t.color == Black && is_red(&t.left);
        let l = ins(t.left.take(), kx, vx);
        if balance { return balance1(t, l); }
        t.left = l;
    } else if t.key < kx {
        let balance = t.color == Black && is_red(&t.right);
        let r = ins(t.right.take(), kx, vx);
        if balance { return balance2(t, r); }
        t.right = r;
    } else {
        t.val = vx;
    }
    Some(t)
}

fn insert(t: Tree, k: i64, v: bool) -> Tree {
    let red = is_red(&t);
    let mut t = ins(t, k, v);
    if red { t.as_mut().unwrap().color = Black; }
    t
}

fn fold<F: Fn(i64, bool, i64) -> i64>(f: &F, t: &Tree, b: i64) -> i64 {
    match t {
        None => b,
        Some(n) => fold(f, &n.right, f(n.key, n.val, fold(f, &n.left, b))),
    }
}

fn main() {
    let mut n: i64 = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(4200000);
    let mut m: Tree = None;
    while n > 0 {
        n -= 1;
        m = insert(m, n, n % 10 == 0);
    }
    println!("{}", fold(&|_, v, r| if v { r + 1 } else { r }, &m, 0));
}
