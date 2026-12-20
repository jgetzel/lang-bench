#![allow(dead_code)]

pub const B: u64 = 1_000_000_000;

pub fn epley(g: u32, n: u32) -> Option<u64> {
    if n < 1 || n > 10 {
        None
    } else if n == 1 {
        Some(g as u64)
    } else {
        Some((g as u64 * (30 + n as u64) + 15) / 30)
    }
}

pub fn per_unit(lb: bool) -> u64 {
    if lb {
        45_359_237
    } else {
        100_000_000
    }
}

pub fn tenths(lb: bool, g: u32) -> u64 {
    let u = per_unit(lb);
    (2 * (g as u64) * 1_000_000 + u) / (2 * u)
}

pub fn hundredths(lb: bool, g: u32) -> u64 {
    let u = per_unit(lb);
    (2 * (g as u64) * 10_000_000 + u) / (2 * u)
}

pub fn grams(lb: bool, h: u32) -> u64 {
    (2 * (h as u64) * per_unit(lb) + 10_000_000) / 20_000_000
}

fn above(lb: bool, gs: &[u32], a: u64) -> u64 {
    let mut s = 0;
    let mut j = 0;
    while j < gs.len() {
        let b = tenths(lb, gs[j]);
        if b > a && (s == 0 || b < s) {
            s = b;
        }
        j += 1;
    }
    s
}

fn least_jump(lb: bool, gs: &[u32], least: u64) -> u64 {
    let mut best = 0;
    let mut i = 0;
    while i < gs.len() {
        let a = tenths(lb, gs[i]);
        let s = above(lb, gs, a);
        if s != 0 && s - a >= least && (best == 0 || s - a < best) {
            best = s - a;
        }
        i += 1;
    }
    best
}

fn heaviest(gs: &[u32]) -> u32 {
    let mut m = 0;
    let mut i = 0;
    while i < gs.len() {
        if gs[i] > m {
            m = gs[i];
        }
        i += 1;
    }
    m
}

pub fn step(lb: bool, gs: &[u32]) -> (u64, bool) {
    let least = if lb { 25 } else { 10 };
    let j = least_jump(lb, gs, least);
    if j != 0 {
        (j * 10, true)
    } else {
        let light = gs.len() > 0 && (heaviest(gs) as u64) * 100_000 < 50 * 45_359_237;
        let full = if lb { 500 } else { 250 };
        (if light { full / 2 } else { full }, false)
    }
}

#[derive(Clone, Copy)]
pub struct Set {
    pub g: u32,
    pub r: u32,
}

pub fn top(sets: &[Set], from: usize) -> Option<u32> {
    if from >= sets.len() {
        return None;
    }
    let mut m = 0;
    let mut i = from;
    while i < sets.len() {
        if sets[i].g > m {
            m = sets[i].g;
        }
        i += 1;
    }
    Some(m)
}

pub fn last_n(len: usize, n: u32) -> usize {
    if (n as usize) < len {
        len - n as usize
    } else {
        0
    }
}

pub fn near(g: u32, t: u32) -> bool {
    100 * (g as u64) >= 95 * (t as u64)
}

pub fn fits(sets: &[Set], n: u32, lo: u32, hi: u32) -> bool {
    match top(sets, last_n(sets.len(), n)) {
        None => false,
        Some(t) => {
            let mut i = 0;
            while i < sets.len() {
                let r = sets[i].r as u64;
                if near(sets[i].g, t) && (r + 2 < lo as u64 || r > hi as u64 + 3) {
                    return false;
                }
                i += 1;
            }
            true
        }
    }
}

#[derive(Clone, Copy)]
pub struct Tally {
    pub at: usize,
    pub most: u32,
    pub fewest: u32,
    pub reached: usize,
    pub cap: u32,
}

pub fn tally_one(x: Tally, s: Set, t: u32, hi: u32) -> Tally {
    if near(s.g, t) {
        Tally {
            at: x.at + 1,
            most: if x.at == 0 || s.r > x.most { s.r } else { x.most },
            fewest: if x.at == 0 || s.r < x.fewest { s.r } else { x.fewest },
            reached: if s.r >= hi { x.reached + 1 } else { x.reached },
            cap: if s.g == t && s.r > x.cap { s.r } else { x.cap },
        }
    } else {
        x
    }
}

pub fn tally(sets: &[Set], from: usize, t: u32, hi: u32) -> Tally {
    let mut x = Tally { at: 0, most: 0, fewest: 0, reached: 0, cap: 0 };
    let mut i = from;
    while i < sets.len() {
        x = tally_one(x, sets[i], t, hi);
        i += 1;
    }
    x
}

pub fn past_fewest_near(sets: &[Set], g: u64) -> u64 {
    let mut m = 0;
    let mut i = 0;
    while i < sets.len() {
        m = past_one(m, sets[i], g);
        i += 1;
    }
    m
}

pub fn past_one(m: u64, s: Set, g: u64) -> u64 {
    let x = s.g as u64;
    let r = s.r as u64;
    let apart = if x > g { x - g } else { g - x };
    if r > 0 && apart < 300 && (m == 0 || r + 1 < m) {
        r + 1
    } else {
        m
    }
}

pub fn each(sets: &[Set], from: usize, t: u32, n: u32, plus: bool, other: u64, lo: u64, cap: u64) -> Vec<u64> {
    let mut out = Vec::new();
    let mut i = from;
    while i < sets.len() && out.len() < n as usize {
        out.push(each_one(sets[i], t, plus, other, lo, cap));
        i += 1;
    }
    while out.len() < n as usize {
        out.push(clamp(other, lo, cap));
    }
    out
}

pub fn each_one(s: Set, t: u32, plus: bool, other: u64, lo: u64, cap: u64) -> u64 {
    let r = if near(s.g, t) {
        if plus {
            s.r as u64 + 1
        } else {
            s.r as u64
        }
    } else {
        other
    };
    clamp(r, lo, cap)
}

pub fn clamp(x: u64, lo: u64, hi: u64) -> u64 {
    let y = if x > hi { hi } else { x };
    if y < lo {
        lo
    } else {
        y
    }
}

#[derive(Clone, Copy, PartialEq)]
pub enum Kind {
    Again,
    Add,
    Holding,
    PastRange,
}

pub struct Plan {
    pub kind: Kind,
    pub reps: Vec<u64>,
    pub reached: usize,
    pub lighter: usize,
    pub missing: usize,
    pub most: u32,
    pub top: u32,
}

pub const HOLD_FROM: i32 = 14;

pub fn kind_of(n: u32, hi: u32, off: i32, work: usize, x: Tally) -> Kind {
    if x.most as u64 > hi as u64 + 3 {
        Kind::PastRange
    } else if off >= HOLD_FROM {
        Kind::Holding
    } else if work >= n as usize && x.reached == work {
        Kind::Add
    } else {
        Kind::Again
    }
}

pub fn start_of(m: u64, lo: u64, hi: u64) -> u64 {
    if m == 0 {
        lo
    } else {
        clamp(m, lo, hi)
    }
}

pub fn reps_of(kind: Kind, sets: &[Set], later: &[Set], from: usize, t: u32, n: u32, lo: u32, hi: u32, step_g: u32, x: Tally) -> Vec<u64> {
    match kind {
        Kind::PastRange => Vec::new(),
        Kind::Holding => each(sets, from, t, n, false, x.fewest as u64, 1, if x.cap == 0 { x.most as u64 } else { x.cap as u64 }),
        Kind::Add => {
            let start = start_of(past_fewest_near(later, t as u64 + step_g as u64), lo as u64, hi as u64);
            each(&[], 0, t, n, false, start, 0, start)
        }
        Kind::Again => each(sets, from, t, n, true, x.fewest as u64 + 1, 0, hi as u64),
    }
}

pub fn at_least_one(n: u32) -> u32 {
    if n < 1 {
        1
    } else {
        n
    }
}

pub fn plan(n: u32, lo: u32, hi: u32, step_g: u32, off: i32, sets: &[Set], later: &[Set]) -> Option<Plan> {
    let n = at_least_one(n);
    let from = last_n(sets.len(), n);
    match top(sets, from) {
        None => None,
        Some(t) => {
            let x = tally(sets, from, t, hi);
            let work = sets.len() - from;
            let kind = kind_of(n, hi, off, work, x);
            let reps = reps_of(kind, sets, later, from, t, n, lo, hi, step_g, x);
            Some(Plan { kind, reps, reached: x.reached, lighter: work - x.at, missing: n as usize - work, most: x.most, top: t })
        }
    }
}

struct Rng(u64);
impl Rng {
    fn below(&mut self, n: u64) -> u64 {
        self.0 = self.0.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        (self.0 >> 33) % n
    }
}

fn set(r: &mut Rng) -> Set {
    Set { g: 20000 + r.below(80) as u32 * 1250, r: r.below(13) as u32 }
}

fn main() {
    let n: u64 = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(1000);
    let mut r = Rng(3);
    let (mut steps, mut seen, mut planned, mut reps, mut est, mut units) = (0u64, 0u64, 0u64, 0u64, 0u64, 0u64);
    let mut kinds = [0u64; 4];
    let mut parts = [0u64; 5];
    for _ in 0..n {
        let lb = r.below(2) == 0;
        let sets: Vec<Set> = (0..1 + r.below(6)).map(|_| set(&mut r)).collect();
        let later: Vec<Set> = (0..r.below(4)).map(|_| set(&mut r)).collect();
        let gs: Vec<u32> = (0..1 + r.below(10)).map(|_| 20000 + r.below(80) as u32 * 1250).collect();
        let (st, s) = step(lb, &gs);
        steps += st;
        seen += s as u64;
        let lines = 3 + r.below(3) as u32;
        let lo = 5 + r.below(4) as u32;
        let hi = lo + 2 + r.below(4) as u32;
        let off = r.below(30) as i32;
        if let Some(p) = plan(lines, lo, hi, grams(lb, st as u32) as u32, off, &sets, &later) {
            planned += 1;
            kinds[p.kind as usize] += 1;
            reps += p.reps.iter().sum::<u64>();
            parts[0] += p.reached as u64;
            parts[1] += p.lighter as u64;
            parts[2] += p.missing as u64;
            parts[3] += p.most as u64;
            parts[4] += p.top as u64;
        }
        for x in &sets {
            est += epley(x.g, x.r).unwrap_or(0);
            units += tenths(lb, x.g) + hundredths(lb, x.g);
        }
    }
    println!(
        "lifts={} steps={} seen={} planned={} kinds={},{},{},{} reps={} reached={} lighter={} missing={} most={} top={} est={} units={}",
        n, steps, seen, planned, kinds[0], kinds[1], kinds[2], kinds[3], reps, parts[0], parts[1], parts[2], parts[3], parts[4], est, units
    );
}
