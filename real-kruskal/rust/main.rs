// Rust port of ../lean/Kruskal.lean: same algorithm, same generated input, same output.

struct UF {
    parent: Vec<usize>,
    size: Vec<usize>,
}

impl UF {
    fn new(n: usize) -> UF {
        UF { parent: (0..n).collect(), size: vec![1; n] }
    }
    fn find(&mut self, x: usize) -> usize {
        let p = self.parent[x];
        if p == x {
            return x;
        }
        let r = self.find(p);
        self.parent[x] = r;
        r
    }
    fn union(&mut self, a: usize, b: usize) -> bool {
        let ra = self.find(a);
        let rb = self.find(b);
        if ra == rb {
            return false;
        }
        let (sa, sb) = (self.size[ra], self.size[rb]);
        if sa < sb {
            self.parent[ra] = rb;
            self.size[rb] = sa + sb;
        } else {
            self.parent[rb] = ra;
            self.size[ra] = sa + sb;
        }
        true
    }
}

struct WEdge {
    u: usize,
    v: usize,
    w: usize,
}

fn gen_edges(n: usize, m: usize) -> Vec<WEdge> {
    let mut s: u64 = 0x9E3779B97F4A7C15;
    let mut es = Vec::with_capacity(m);
    let mut next = || {
        s = s.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        s
    };
    for _ in 0..m {
        let a = (next() >> 33) as usize % n;
        let b = (next() >> 33) as usize % n;
        let w = (next() >> 40) as usize % 10000;
        es.push(WEdge { u: a, v: b, w });
    }
    es
}

fn kruskal(n: usize, es: &[WEdge]) -> (usize, usize) {
    let mut sorted: Vec<&WEdge> = es.iter().collect();
    sorted.sort_unstable_by_key(|e| (e.w, e.u, e.v));
    let mut uf = UF::new(n);
    let (mut total, mut used) = (0, 0);
    for e in sorted {
        if uf.union(e.u, e.v) {
            total += e.w;
            used += 1;
        }
    }
    (total, used)
}

fn component_curve(n: usize, es: &[WEdge], step: usize) -> usize {
    let mut uf = UF::new(n);
    let mut comps = n;
    let mut acc: usize = 0;
    for (i, e) in es.iter().enumerate() {
        if uf.union(e.u, e.v) {
            comps -= 1;
        }
        if i % step == 0 {
            acc = (acc * 31 + comps) % 1000000007; // Lean accumulates a bignum and reduces once; same result mod p
        }
    }
    acc
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(100000);
    let es = gen_edges(n, n * 4);
    let (total, used) = kruskal(n, &es);
    let curve = component_curve(n, &es, 1000);
    println!("{} {}", total * 1000003 + used * 31 + curve, used);
}
