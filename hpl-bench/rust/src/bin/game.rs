use std::time::Instant;

#[derive(Clone, Copy)]
struct Entity { x: f64, y: f64, vx: f64, vy: f64, hp: u32, kind: u8 }

struct Node { l: Option<Box<Node>>, r: Option<Box<Node>>, w: u32 }

struct World { ents: Vec<Entity>, rng: u64, level: Option<Box<Node>>, epoch: u64, path_acc: u64 }

const W: f64 = 1000.0;
const DT: f64 = 1.0 / 60.0;
const G: usize = 64;
const CELL: f64 = W / 64.0;
const R2: f64 = 9.0;
const TREE_NODES: usize = 100000;

fn next(s: u64) -> u64 { s.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407) }
fn unit(s: u64) -> f64 { (s >> 11) as f64 / 9007199254740992.0 }

fn spawn(s: u64) -> (Entity, u64) {
    let s1 = next(s); let s2 = next(s1); let s3 = next(s2); let s4 = next(s3); let s5 = next(s4);
    let k = ((s5 >> 33) % 4) as u8;
    (Entity { x: unit(s1) * W, y: unit(s2) * W, vx: (unit(s3) - 0.5) * 120.0, vy: (unit(s4) - 0.5) * 120.0, hp: 60 + 20 * k as u32, kind: k }, s5)
}

fn spawn_to(n: usize, es: &mut Vec<Entity>, mut s: u64) -> u64 {
    while es.len() < n { let (e, s2) = spawn(s); es.push(e); s = s2; }
    s
}

fn build_tree(epoch: u64, n: usize, d: u32, i: usize) -> Option<Box<Node>> {
    if d == 0 || i >= n { return None; }
    Some(Box::new(Node {
        l: build_tree(epoch, n, d - 1, 2 * i + 1),
        r: build_tree(epoch, n, d - 1, 2 * i + 2),
        w: ((i as u64).wrapping_mul(2654435761).wrapping_add(epoch.wrapping_mul(40503)) & 0xffffffff) as u32,
    }))
}

fn walk(mut t: &Option<Box<Node>>, mut bits: u64, mut acc: u64) -> u64 {
    while let Some(n) = t {
        acc = acc.wrapping_add(n.w as u64);
        t = if bits & 1 == 0 { &n.l } else { &n.r };
        bits >>= 1;
    }
    acc
}

fn tree_sum(t: &Option<Box<Node>>) -> u64 {
    match t { None => 0, Some(n) => tree_sum(&n.l).wrapping_add(tree_sum(&n.r)).wrapping_add(n.w as u64) }
}

fn bounce(p: f64, v: f64) -> (f64, f64) {
    let q = p + v * DT;
    if q < 0.0 { (-q, -v) } else if q >= W { (2.0 * W - q, -v) } else { (q, v) }
}

fn cell_of(e: &Entity) -> usize {
    ((e.x / CELL) as u64).min(G as u64 - 1) as usize * G + ((e.y / CELL) as u64).min(G as u64 - 1) as usize
}

fn broad_phase(es: &[Entity]) -> Vec<u32> {
    let cells: Vec<usize> = es.iter().map(cell_of).collect();
    let mut start = vec![0usize; G * G + 1];
    for &c in &cells { start[c + 1] += 1; }
    for i in 0..G * G { start[i + 1] += start[i]; }
    let mut pos = start.clone();
    let mut order = vec![0usize; es.len()];
    for i in 0..es.len() { let c = cells[i]; order[pos[c]] = i; pos[c] += 1; }
    let mut dmg = vec![0u32; es.len()];
    for c in 0..G * G {
        let hi = start[c + 1];
        for a in start[c]..hi {
            let ea = es[order[a]];
            for b in a + 1..hi {
                let eb = es[order[b]];
                let dx = ea.x - eb.x;
                let dy = ea.y - eb.y;
                if dx * dx + dy * dy < R2 { dmg[order[a]] += 1; dmg[order[b]] += 1; }
            }
        }
    }
    dmg
}

fn step(n: usize, k: usize, f: usize, w: &mut World) {
    for e in w.ents.iter_mut() {
        let (x, vx) = bounce(e.x, e.vx);
        let (y, vy) = bounce(e.y, e.vy);
        e.x = x; e.y = y; e.vx = vx; e.vy = vy;
    }
    let dmg = broad_phase(&w.ents);
    for (e, d) in w.ents.iter_mut().zip(dmg.iter()) { e.hp = if e.hp > *d { e.hp - *d } else { 0 }; }
    w.ents.retain(|e| e.hp > 0);
    w.rng = spawn_to(n, &mut w.ents, w.rng);
    w.path_acc = w.path_acc.wrapping_add(walk(&w.level, (f as u64).wrapping_mul(0x9E3779B97F4A7C15), 0));
    if (f + 1) % k == 0 {
        w.epoch += 1;
        w.level = build_tree(w.epoch, TREE_NODES, 20, 0);
    }
}

fn mix(h: u64, v: u64) -> u64 { (h ^ v).wrapping_mul(1099511628211) }

fn checksum(w: &World) -> u64 {
    let mut h = 14695981039346656037u64;
    for e in &w.ents {
        h = mix(mix(mix(mix(mix(h, e.x.to_bits()), e.y.to_bits()), e.hp as u64), e.kind as u64), e.vx.to_bits());
    }
    mix(mix(mix(h, w.ents.len() as u64), tree_sum(&w.level)), w.path_acc)
}

fn pct(a: &[u64], num: usize, den: usize) -> u64 { a[(a.len() * num + den - 1) / den - 1] }

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let json = args.iter().any(|a| a == "--json");
    let nums: Vec<usize> = args.iter().filter_map(|a| a.parse().ok()).collect();
    let n = *nums.get(0).unwrap_or(&20000);
    let frames = *nums.get(1).unwrap_or(&3000);
    let k = *nums.get(2).unwrap_or(&250);
    let mut es = Vec::new();
    let rng = spawn_to(n, &mut es, 88172645463325252);
    let mut w = World { ents: es, rng, level: build_tree(0, TREE_NODES, 20, 0), epoch: 0, path_acc: 0 };
    let mut times: Vec<u64> = Vec::with_capacity(frames);
    let t00 = Instant::now();
    for f in 0..frames {
        let t0 = Instant::now();
        step(n, k, f, &mut w);
        times.push(t0.elapsed().as_nanos() as u64);
    }
    let total = t00.elapsed().as_nanos();
    let ck = checksum(&w);
    let mut sorted = times.clone();
    sorted.sort();
    let ps = [("p50", pct(&sorted, 50, 100)), ("p90", pct(&sorted, 90, 100)), ("p99", pct(&sorted, 99, 100)), ("p999", pct(&sorted, 999, 1000)), ("max", *sorted.last().unwrap())];
    let mut idx: Vec<usize> = (0..frames).collect();
    idx.sort_by(|&a, &b| times[b].cmp(&times[a]).then(a.cmp(&b)));
    let worst = &idx[..5.min(frames)];
    if json {
        let psj: Vec<String> = ps.iter().map(|(m, v)| format!("\"{}_ns\":{}", m, v)).collect();
        let wj: Vec<String> = worst.iter().map(|&f| format!("[{},{}]", f, times[f])).collect();
        let tj = if args.iter().any(|a| a == "--times") { format!(",\"times\":[{}]", times.iter().map(|t| t.to_string()).collect::<Vec<_>>().join(",")) } else { String::new() };
        println!("{{\"bench\":\"game\",\"lang\":\"rust\",\"n\":{},\"frames\":{},\"k\":{},\"checksum\":{},\"total_ns\":{},{},\"worst\":[{}]{}}}", n, frames, k, ck, total, psj.join(","), wj.join(","), tj);
    } else {
        println!("game rust config n={} frames={} k={}", n, frames, k);
        println!("game rust checksum {}", ck);
        println!("game rust total_ns {}", total);
        for (m, v) in ps { println!("game rust {}_ns {}", m, v); }
        for (r, &f) in worst.iter().enumerate() {
            println!("game rust worst rank={} frame={} ns={} rebuild={}", r + 1, f, times[f], (f + 1) % k == 0);
        }
    }
}
