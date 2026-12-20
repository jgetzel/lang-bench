const P: u64 = 1000000007;

enum H {
    Nil,
    Node(u64, u64, Vec<H>),
}

fn merge(a: H, b: H) -> H {
    match (a, b) {
        (H::Nil, b) => b,
        (a, H::Nil) => a,
        (H::Node(t1, i1, mut c1), H::Node(t2, i2, mut c2)) => {
            if t1 <= t2 {
                let b = H::Node(t2, i2, std::mem::take(&mut c2));
                c1.push(b);
                H::Node(t1, i1, c1)
            } else {
                let a = H::Node(t1, i1, std::mem::take(&mut c1));
                c2.push(a);
                H::Node(t2, i2, c2)
            }
        }
    }
}

fn merge_pairs(mut kids: Vec<H>) -> H {
    let mut pairs = Vec::new();
    while let Some(a) = kids.pop() {
        match kids.pop() {
            Some(b) => pairs.push(merge(a, b)),
            None => pairs.push(a),
        }
    }
    let mut acc = H::Nil;
    while let Some(h) = pairs.pop() {
        acc = merge(h, acc);
    }
    acc
}

struct S {
    heap: H,
    now: u64,
    done: u64,
    sum: u64,
    rng: u64,
}

impl S {
    fn rand(&mut self, m: u64) -> u64 {
        self.rng = (self.rng * 1103515245 + 12345) % 2147483648;
        (self.rng / 65536) % m
    }
    fn push(&mut self, t: u64, id: u64) {
        let h = std::mem::replace(&mut self.heap, H::Nil);
        self.heap = merge(H::Node(t, id, Vec::new()), h);
    }
    fn pop(&mut self) -> Option<(u64, u64)> {
        match std::mem::replace(&mut self.heap, H::Nil) {
            H::Nil => None,
            H::Node(t, i, cs) => {
                self.heap = merge_pairs(cs);
                Some((t, i))
            }
        }
    }
    fn handle(&mut self, t: u64, id: u64) {
        self.now = t;
        self.done += 1;
        self.sum = (self.sum * 31 + t + id) % P;
        let k = self.rand(4);
        if k == 3 {
            return;
        }
        let d1 = self.rand(50);
        self.push(t + 1 + d1, (id * 7 + k) % 1000);
        if k == 0 {
            let d2 = self.rand(20);
            self.push(t + 1 + d2, (id + 3) % 1000);
        }
    }
}

fn main() {
    let n: u64 = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(1000);
    let mut s = S { heap: H::Nil, now: 0, done: 0, sum: 0, rng: 42 };
    for i in 0..1000 {
        s.push(i * 3, i);
    }
    for _ in 0..n {
        match s.pop() {
            None => break,
            Some((t, i)) => s.handle(t, i),
        }
    }
    println!("{} {} {}", s.sum, s.done, s.now);
}
