const P: u64 = 1000000007;

enum Doc {
    Text(String),
    Line,
    Nest(usize, Box<Doc>),
    Cat(Box<Doc>, Box<Doc>),
    Group(Box<Doc>),
}
use Doc::*;

fn cat(a: Doc, b: Doc) -> Doc {
    Cat(Box::new(a), Box::new(b))
}

trait Pretty {
    fn pretty(&self) -> Doc;
}

impl Pretty for u64 {
    fn pretty(&self) -> Doc {
        Text(self.to_string())
    }
}
impl Pretty for bool {
    fn pretty(&self) -> Doc {
        Text(if *self { "yes" } else { "no" }.to_string())
    }
}
impl<A: Pretty, B: Pretty> Pretty for (A, B) {
    fn pretty(&self) -> Doc {
        Group(Box::new(cat(
            Text("<".into()),
            cat(Nest(1, Box::new(cat(self.0.pretty(), cat(Text(",".into()), cat(Line, self.1.pretty()))))), Text(">".into())),
        )))
    }
}
impl<A: Pretty> Pretty for Vec<A> {
    fn pretty(&self) -> Doc {
        fn items<A: Pretty>(xs: &[A]) -> Doc {
            match xs {
                [] => Text(String::new()),
                [x] => x.pretty(),
                [x, rest @ ..] => cat(x.pretty(), cat(Text(",".into()), cat(Line, items(rest)))),
            }
        }
        Group(Box::new(cat(Text("[".into()), cat(Nest(1, Box::new(items(self))), Text("]".into())))))
    }
}

enum T {
    Leaf(Vec<(u64, bool)>),
    Bin(Box<T>, Box<T>, bool),
}

impl Pretty for T {
    fn pretty(&self) -> Doc {
        match self {
            T::Leaf(xs) => Group(Box::new(cat(Text("leaf".into()), Nest(2, Box::new(cat(Line, xs.pretty())))))),
            T::Bin(a, b, f) => Group(Box::new(cat(
                Text("(".into()),
                cat(
                    Nest(1, Box::new(cat(a.pretty(), cat(Line, b.pretty())))),
                    cat(Text(if *f { " +)" } else { " -)" }.into()), Line),
                ),
            ))),
        }
    }
}

fn build(d: u64, seed: u64) -> T {
    if d == 0 {
        T::Leaf((0..seed % 4 + 1).map(|i| (seed + i, (seed + i) % 2 == 0)).collect())
    } else {
        T::Bin(Box::new(build(d - 1, seed * 3 + 1)), Box::new(build(d - 1, seed * 5 + 2)), seed % 2 == 0)
    }
}

fn flat_w(d: &Doc) -> usize {
    match d {
        Text(s) => s.chars().count(),
        Line => 1,
        Nest(_, d) | Group(d) => flat_w(d),
        Cat(a, b) => flat_w(a) + flat_w(b),
    }
}

struct St {
    col: usize,
    hash: u64,
    chars: u64,
}

impl St {
    fn emit(&mut self, c: char) {
        self.hash = (self.hash * 131 + c as u64) % P;
        self.chars += 1;
        self.col = if c == '\n' { 0 } else { self.col + 1 };
    }
}

fn go(w: usize, st: &mut St, ind: usize, flat: bool, d: &Doc) {
    match d {
        Text(s) => s.chars().for_each(|c| st.emit(c)),
        Line => {
            if flat {
                st.emit(' ');
            } else {
                st.emit('\n');
                for _ in 0..ind {
                    st.emit(' ');
                }
            }
        }
        Nest(n, d) => go(w, st, ind + n, flat, d),
        Cat(a, b) => {
            go(w, st, ind, flat, a);
            go(w, st, ind, flat, b);
        }
        Group(d) => {
            let f = flat || st.col + flat_w(d) <= w;
            go(w, st, ind, f, d)
        }
    }
}

fn main() {
    let depth: u64 = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(8);
    let doc = build(depth, 1).pretty();
    let mut st = St { col: 0, hash: 0, chars: 0 };
    go(60, &mut st, 0, false, &doc);
    println!("{} {}", st.hash, st.chars);
}
