// n-queens with lists: all solutions, built row by row as cons lists that share their tails (Rc). Ported from Koka's
// test/bench/haskell/nqueens.hs.
use std::rc::Rc;

struct Node<T> { head: T, tail: List<T> }
type List<T> = Option<Rc<Node<T>>>;
type Soln = List<i64>;

fn cons<T>(head: T, tail: List<T>) -> List<T> { Some(Rc::new(Node { head, tail })) }

// A long list must not be dropped by recursion: free the cells this one was the last owner of in a loop.
impl<T> Drop for Node<T> {
    fn drop(&mut self) {
        let mut next = self.tail.take();
        while let Some(rc) = next {
            match Rc::try_unwrap(rc) {
                Ok(mut node) => next = node.tail.take(),
                Err(_) => break,
            }
        }
    }
}

fn safe(queen: i64, mut diag: i64, mut xs: &Soln) -> bool {
    while let Some(n) = xs {
        let q = n.head;
        if queen == q || queen == q + diag || queen == q - diag { return false; }
        diag += 1;
        xs = &n.tail;
    }
    true
}

fn append_safe(n: i64, soln: &Soln, mut solns: List<Soln>) -> List<Soln> {
    for k in (1..=n).rev() {
        if safe(k, 1, soln) { solns = cons(cons(k, soln.clone()), solns); }
    }
    solns
}

fn extend(n: i64, mut acc: List<Soln>, mut solns: &List<Soln>) -> List<Soln> {
    while let Some(node) = solns {
        acc = append_safe(n, &node.head, acc);
        solns = &node.tail;
    }
    acc
}

fn find_solutions(n: i64, k: i64) -> List<Soln> {
    if k == 0 { cons(None, None) } else { extend(n, None, &find_solutions(n, k - 1)) }
}

fn main() {
    let n: i64 = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(13);
    let solns = find_solutions(n, n);
    let (mut len, mut xs) = (0, &solns);
    while let Some(node) = xs { len += 1; xs = &node.tail; }
    println!("{}", len);
}
