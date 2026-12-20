use std::collections::{BTreeSet, HashMap};

pub fn has(v: &Vec<u32>, x: u32) -> bool {
    let mut i: usize = 0;
    while i < v.len() {
        if v[i] == x {
            return true;
        }
        i += 1;
    }
    false
}

pub fn push_all(out: Vec<u32>, v: &Vec<u32>) -> Vec<u32> {
    let mut out = out;
    let mut i: usize = 0;
    while i < v.len() {
        out.push(v[i]);
        i += 1;
    }
    out
}

pub fn without(v: &Vec<u32>, ex: &Vec<u32>) -> Vec<u32> {
    let mut out: Vec<u32> = Vec::new();
    let mut i: usize = 0;
    while i < v.len() {
        if !has(ex, v[i]) {
            out.push(v[i]);
        }
        i += 1;
    }
    out
}

pub fn within(v: &Vec<u32>, inc: &Vec<u32>) -> Vec<u32> {
    let mut out: Vec<u32> = Vec::new();
    let mut i: usize = 0;
    while i < v.len() {
        if has(inc, v[i]) {
            out.push(v[i]);
        }
        i += 1;
    }
    out
}

pub fn receive(done: &Vec<u32>, pending: &Vec<u32>, applied: &Vec<u32>) -> (Vec<u32>, Vec<u32>) {
    let took = within(pending, done);
    (without(pending, done), push_all(push_all(Vec::new(), applied), &took))
}

pub fn lacked(incs: &Vec<Vec<u32>>, x: u32) -> bool {
    let mut j: usize = 0;
    while j < incs.len() {
        if !has(&incs[j], x) {
            return true;
        }
        j += 1;
    }
    false
}

pub fn has_first(inc: &Vec<u32>, v: &Vec<u32>, n: usize) -> bool {
    let mut i: usize = 0;
    while i < n && i < v.len() {
        if !has(inc, v[i]) {
            return false;
        }
        i += 1;
    }
    true
}

pub fn prune(applied: &Vec<u32>, incs: &Vec<Vec<u32>>) -> (Vec<u32>, Vec<bool>) {
    let mut needed: Vec<u32> = Vec::new();
    let mut i: usize = 0;
    while i < applied.len() {
        if lacked(incs, applied[i]) {
            needed.push(applied[i]);
        }
        i += 1;
    }
    let old: usize = if needed.len() > 100 { needed.len() - 100 } else { 0 };
    let mut newest: Vec<u32> = Vec::new();
    let mut k: usize = old;
    while k < needed.len() {
        newest.push(needed[k]);
        k += 1;
    }
    let mut keep: Vec<bool> = Vec::new();
    let mut j: usize = 0;
    while j < incs.len() {
        keep.push(has_first(&incs[j], &needed, old));
        j += 1;
    }
    (newest, keep)
}

fn carried(url: &str) -> bool {
    let path: Vec<&str> = url.split('?').next().unwrap_or("").split('/').filter(|s| !s.is_empty()).collect();
    path.first() == Some(&"api") && path[1..] != ["changes"]
}

const TABLES: [&str; 8] = ["foods", "entries", "weights", "days", "workouts", "sets", "programs", "targets"];
const PEOPLE: u64 = 16;

struct Rng(u64);
impl Rng {
    fn below(&mut self, n: u64) -> u64 {
        self.0 = self.0.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        (self.0 >> 33) % n
    }
}

#[derive(Clone, Copy, PartialEq)]
enum Op {
    Insert,
    Update,
}

struct Change {
    id: i64,
    tbl: String,
    key: String,
    #[allow(dead_code)]
    op: Op,
}

#[derive(Default)]
struct Server {
    log: Vec<Change>,
    applied: HashMap<String, i64>,
    rows: HashMap<String, u64>,
    inbox: Vec<String>,
}

struct Pull {
    since: i64,
    pending: Vec<String>,
    fresh: Vec<String>,
    watch: Vec<String>,
}

struct Answer {
    url: String,
    status: u16,
    hash: u64,
}

struct Changes {
    applied: Vec<String>,
    seqs: Vec<i64>,
    cursor: i64,
    answers: Vec<Answer>,
}

fn fnv1a(bytes: &[u8]) -> u64 {
    let mut h: u64 = 0xcbf29ce484222325;
    for &b in bytes {
        h ^= b as u64;
        h = h.wrapping_mul(0x100000001b3);
    }
    h
}

fn table_of(url: &str) -> &str {
    url.split('?').next().unwrap_or("").split('/').filter(|s| !s.is_empty()).nth(1).unwrap_or("")
}

impl Server {
    fn append(&mut self, next: &mut i64, tbl: &str, key: String, op: Op) {
        *next += 1;
        self.log.push(Change { id: *next, tbl: tbl.to_string(), key, op });
    }

    fn apply_inbox(&mut self, r: &mut Rng, next: &mut i64) {
        let inbox = std::mem::take(&mut self.inbox);
        for w in inbox {
            let tbl = TABLES[r.below(8) as usize];
            let n = self.rows.get(tbl).copied().unwrap_or(0);
            let op = if r.below(2) == 0 || n == 0 { Op::Insert } else { Op::Update };
            let row = if op == Op::Insert { n } else { r.below(n) };
            self.append(next, tbl, format!("{{\"id\":{}}}", row), op);
            if op == Op::Insert {
                self.rows.insert(tbl.to_string(), n + 1);
            }
            self.append(next, "applied_writes", format!("{{\"id\":\"{}\"}}", w), Op::Insert);
            self.applied.insert(w, *next);
        }
    }

    fn body(&self, url: &str, cursor: i64) -> String {
        let tbl = table_of(url);
        let rows = self.rows.get(tbl).copied().unwrap_or(0);
        let keys: usize = self.log.iter().rev().take(8).filter(|c| c.tbl == tbl).map(|c| c.key.len()).sum();
        format!("{{\"url\":\"{}\",\"rows\":{},\"keys\":{},\"cursor\":{}}}", url, rows, keys, cursor)
    }

    fn changes(&self, p: &Pull, have: &HashMap<String, u64>) -> Changes {
        let cursor = self.log.last().map_or(0, |c| c.id);
        let mut applied: Vec<(i64, String)> = p.pending.iter().filter_map(|w| self.applied.get(w).map(|&s| (s, w.clone()))).collect();
        applied.sort();
        let from = self.log.partition_point(|c| c.id <= p.since);
        let changed: Vec<String> = self.log[from..].iter().map(|c| c.tbl.as_str()).collect::<BTreeSet<_>>().into_iter().map(String::from).collect();
        let due = |w: &String| match w.split_once(' ') {
            None => Some(w.clone()),
            Some((ts, u)) => ts.split(',').any(|t| changed.iter().any(|c| c == t)).then(|| u.to_string()),
        };
        let mut asked = p.fresh.clone();
        if !changed.is_empty() {
            asked.extend(p.watch.iter().filter_map(due));
        }
        let answers = asked
            .into_iter()
            .map(|url| {
                if !carried(&url) {
                    return Answer { url, status: 400, hash: 0 };
                }
                let hash = fnv1a(self.body(&url, cursor).as_bytes());
                let status = if have.get(&url) == Some(&hash) { 304 } else { 200 };
                Answer { url, status, hash }
            })
            .collect();
        Changes { seqs: applied.iter().map(|a| a.0).collect(), applied: applied.into_iter().map(|a| a.1).collect(), cursor, answers }
    }
}

struct Kept {
    url: String,
    hash: u64,
    inc: Vec<u32>,
}

#[derive(Default)]
struct Device {
    names: Vec<String>,
    ids: HashMap<String, u32>,
    pending: Vec<u32>,
    applied: Vec<u32>,
    cursor: Option<i64>,
    kept: Vec<Kept>,
}

fn uuid(r: &mut Rng) -> String {
    format!("{:08x}-{:04x}-4{:03x}-{:04x}-{:012x}", r.below(1 << 32), r.below(1 << 16), r.below(1 << 12), 0x8000 | r.below(1 << 14), r.below(1 << 48))
}

fn url(r: &mut Rng) -> String {
    if r.below(50) == 0 {
        "/api/changes".to_string()
    } else {
        format!("/api/{}?from={}", TABLES[r.below(8) as usize], r.below(4))
    }
}

#[derive(Default)]
struct Totals {
    writes: u64,
    pulls: u64,
    applied: u64,
    seqs: i64,
    ok: u64,
    unchanged: u64,
    refused: u64,
    hashes: u64,
    cursors: i64,
}

fn main() {
    let n: u64 = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(1000);
    let mut r = Rng(7);
    let mut next: i64 = 0;
    let mut servers: Vec<Server> = (0..PEOPLE).map(|_| Server::default()).collect();
    let mut devices: Vec<Device> = (0..PEOPLE).map(|_| Device::default()).collect();
    let mut t = Totals::default();
    for _ in 0..n {
        let u = r.below(PEOPLE) as usize;
        let (s, d) = (&mut servers[u], &mut devices[u]);
        match r.below(10) {
            0..=3 => {
                let w = uuid(&mut r);
                let id = d.names.len() as u32;
                d.names.push(w.clone());
                d.ids.insert(w.clone(), id);
                d.pending.push(id);
                s.inbox.push(w);
                t.writes += 1;
            }
            4..=5 => s.apply_inbox(&mut r, &mut next),
            _ => {
                let fresh = if d.kept.is_empty() || r.below(4) == 0 { vec![url(&mut r)] } else { Vec::new() };
                let watch = d
                    .kept
                    .iter()
                    .map(|k| {
                        let extra = if k.url.len() % 3 == 0 { ",foods" } else { "" };
                        format!("{}{} {}", table_of(&k.url), extra, k.url)
                    })
                    .collect();
                let have: HashMap<String, u64> = d.kept.iter().map(|k| (k.url.clone(), k.hash)).collect();
                let p = Pull { since: d.cursor.unwrap_or(0), pending: d.pending.iter().map(|&i| d.names[i as usize].clone()).collect(), fresh, watch };
                let c = s.changes(&p, &have);
                t.pulls += 1;
                t.applied += c.applied.len() as u64;
                t.seqs = t.seqs.wrapping_add(c.seqs.iter().sum::<i64>());
                t.cursors = t.cursors.wrapping_add(c.cursor);
                let done: Vec<u32> = c.applied.iter().map(|w| d.ids[w]).collect();
                let (pending, applied) = receive(&done, &d.pending, &d.applied);
                d.pending = pending;
                d.applied = applied;
                for a in c.answers {
                    t.hashes = t.hashes.wrapping_add(a.hash);
                    match a.status {
                        200 => {
                            t.ok += 1;
                            let inc = d.applied.clone();
                            match d.kept.iter_mut().find(|k| k.url == a.url) {
                                Some(k) => {
                                    k.hash = a.hash;
                                    k.inc = inc;
                                }
                                None => d.kept.push(Kept { url: a.url, hash: a.hash, inc }),
                            }
                        }
                        304 => t.unchanged += 1,
                        _ => t.refused += 1,
                    }
                }
                let incs: Vec<Vec<u32>> = d.kept.iter().map(|k| k.inc.clone()).collect();
                let (newest, keep) = prune(&d.applied, &incs);
                d.applied = newest;
                let mut i = 0;
                d.kept.retain(|_| {
                    i += 1;
                    keep[i - 1]
                });
                d.cursor = Some(c.cursor);
            }
        }
    }
    let pending: usize = devices.iter().map(|d| d.pending.len()).sum();
    let kept: usize = devices.iter().map(|d| d.kept.len()).sum();
    let log: usize = servers.iter().map(|s| s.log.len()).sum();
    println!(
        "steps={} writes={} pulls={} applied={} seqs={} ok={} unchanged={} refused={} hashes={} cursors={} pending={} kept={} log={}",
        n, t.writes, t.pulls, t.applied, t.seqs, t.ok, t.unchanged, t.refused, t.hashes, t.cursors, pending, kept, log
    );
}
