// Rust port of ../lean/Dijkstra.lean: same algorithm, same generated input, same output.

struct Rng(u64);
impl Rng {
    fn next(&mut self) -> u64 {
        self.0 = self.0.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        self.0 >> 33
    }
}

struct Edge {
    to: usize,
    w: usize,
}

struct Graph {
    n: usize,
    adj: Vec<Vec<Edge>>,
}

fn gen_graph(n: usize, deg: usize, seed: u64) -> Graph {
    let mut adj: Vec<Vec<Edge>> = (0..n).map(|_| Vec::new()).collect();
    let mut r = Rng(seed);
    for u in 0..n {
        for _ in 0..deg {
            let a = r.next();
            let b = r.next();
            let v = a as usize % n;
            let w = b as usize % 100 + 1;
            adj[u].push(Edge { to: v, w });
            adj[v].push(Edge { to: u, w });
        }
    }
    Graph { n, adj }
}

// Hand-written binary min-heap of (distance, vertex), as in the Lean program.
#[derive(Default)]
struct Heap {
    data: Vec<(usize, usize)>,
}

impl Heap {
    fn push(&mut self, x: (usize, usize)) {
        self.data.push(x);
        let mut i = self.data.len() - 1;
        while i > 0 {
            let p = (i - 1) / 2;
            if self.data[i].0 < self.data[p].0 {
                self.data.swap(i, p);
                i = p;
            } else {
                break;
            }
        }
    }
    fn pop(&mut self) -> Option<(usize, usize)> {
        let last = self.data.pop()?;
        if self.data.is_empty() {
            return Some(last);
        }
        let top = std::mem::replace(&mut self.data[0], last);
        let a = &mut self.data;
        let n = a.len();
        let mut i = 0;
        loop {
            let l = 2 * i + 1;
            let r = l + 1;
            let mut m = i;
            if l < n && a[l].0 < a[m].0 {
                m = l;
            }
            if r < n && a[r].0 < a[m].0 {
                m = r;
            }
            if m == i {
                break;
            }
            a.swap(i, m);
            i = m;
        }
        Some(top)
    }
}

const INF: usize = 1000000000;

fn dijkstra(g: &Graph, src: usize) -> Vec<usize> {
    let mut dist = vec![INF; g.n];
    dist[src] = 0;
    let mut heap = Heap::default();
    heap.push((0, src));
    while let Some((d, u)) = heap.pop() {
        if d > dist[u] {
            continue;
        }
        for e in &g.adj[u] {
            let nd = d + e.w;
            if nd < dist[e.to] {
                dist[e.to] = nd;
                heap.push((nd, e.to));
            }
        }
    }
    dist
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(20000);
    let g = gen_graph(n, 4, 12345);
    let mut h: u64 = 1469598103934665603;
    let mut reach = 0;
    for k in 0..8 {
        let d = dijkstra(&g, k * 7919 % n);
        for &x in &d {
            if x < INF {
                reach += 1;
                h = (h ^ x as u64).wrapping_mul(1099511628211);
            }
        }
    }
    println!("{} {}", h, reach);
}
