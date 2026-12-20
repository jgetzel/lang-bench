#![allow(dead_code)]

#[derive(Clone, Copy)]
pub enum Goal { Lose, Maintain, Gain }
#[derive(Clone, Copy)]
pub enum Training { Lifting, Cardio, Both, Neither }
#[derive(Clone, Copy)]
pub enum Experience { Beginner, Intermediate, Experienced }
#[derive(Clone, Copy)]
pub enum Mark { Complete, Partial }
#[derive(Clone, Copy)]
pub enum Sex { Male, Female }

pub fn bulk_ceiling(x: Option<Experience>) -> u32 {
    match x {
        Some(Experience::Beginner) => 800,
        Some(Experience::Intermediate) => 575,
        Some(Experience::Experienced) => 350,
        None => 500,
    }
}

pub const KCAL_PER_KG: f64 = 7700.0;
const WINDOW: i64 = 28;
const HALF_LIFE: f64 = 14.0;
const HALL_KCAL: f64 = 24.0;
const DRIFT_KCAL: f64 = 15.0;
const WATER_KG: f64 = 0.05;
const UNKNOWN_KCAL: f64 = 600.0;

fn hmin(a: f64, b: f64) -> f64 {
    if a <= b { a } else { b }
}
fn hmax(a: f64, b: f64) -> f64 {
    if a <= b { b } else { a }
}

pub fn review(m: Option<Mark>, kcal: Option<f64>, n: i64, unknown: i64, typical: Option<f64>) -> bool {
    let under = match (kcal, typical) {
        (Some(k), Some(t)) => k < t * 2.0 / 3.0,
        _ => false,
    };
    matches!(m, Some(Mark::Partial)) || n > 0 && (unknown > 0 || under)
}

pub fn counted_kcal(typical: Option<f64>, m: Option<Mark>, k: Option<f64>, n: i64, unknown: i64) -> Option<f64> {
    match m {
        Some(Mark::Partial) => None,
        Some(Mark::Complete) if unknown == 0 => Some(k.unwrap_or(0.0)),
        None if unknown == 0 && n > 0 && !review(None, k, n, 0, typical) => k,
        _ => None,
    }
}

pub fn median(xs: &[f64]) -> Option<f64> {
    let mut ys = xs.to_vec();
    ys.sort_by(|a, b| a.partial_cmp(b).unwrap_or(core::cmp::Ordering::Equal));
    let l = ys.len();
    if l == 0 {
        return None;
    }
    match (ys.get((l - 1) / 2), ys.get(l / 2)) {
        (Some(a), Some(b)) => Some((a + b) / 2.0),
        _ => None,
    }
}

pub fn typical_on(start: i64, typical: Option<f64>, logs: &[(i64, f64)], d: i64) -> Option<f64> {
    if d >= start {
        return typical;
    }
    let mut near = Vec::new();
    for &(d1, k) in logs {
        if (d - d1).wrapping_abs() <= 14 {
            near.push(k);
        }
    }
    median(&near)
}

pub fn recent(today: i64, xs: &[(i64, f64)]) -> f64 {
    let (mut num, mut den) = (0.0, 0.0);
    for &(d, x) in xs {
        num += age(today, d) * x;
    }
    for &(d, _) in xs {
        den += age(today, d);
    }
    num / den
}

fn age(today: i64, d: i64) -> f64 {
    core::hint::black_box(0.5f64).powf(today.wrapping_sub(d) as f64 / HALF_LIFE)
}

pub type Belief = [f64; 5];

fn noise(z: f64) -> f64 {
    let t = 0.006 * z;
    t * t
}

pub fn weigh_step(restart: bool, z: f64, s: Belief) -> Belief {
    let [w, e, p00, p01, p11] = s;
    if restart {
        return [z, e, noise(z), 0.0, p11];
    }
    let sv = p00 + noise(z);
    let b = 3.0 * sv.sqrt();
    let y = hmax(-b, hmin(b, z - w));
    let (k0, k1) = (p00 / sv, p01 / sv);
    [w + k0 * y, e + k1 * y, (1.0 - k0) * p00, (1.0 - k0) * p01, p11 - k1 * p01]
}

pub fn ate_step(k: f64, v: f64, s: Belief) -> Belief {
    let [w, e, p00, p01, p11] = s;
    let a = -(1.0 / KCAL_PER_KG);
    let b = 1.0 + HALL_KCAL * a;
    [
        w + (k - e) / KCAL_PER_KG,
        e + HALL_KCAL * (k - e) / KCAL_PER_KG,
        p00 + 2.0 * a * p01 + a * a * p11 + WATER_KG * WATER_KG + v,
        b * (p01 + a * p11) + HALL_KCAL * v,
        b * b * p11 + DRIFT_KCAL * DRIFT_KCAL + HALL_KCAL * HALL_KCAL * v,
    ]
}

pub fn unlogged_step(v: f64, s: Belief) -> Belief {
    let [w, e, p00, p01, p11] = s;
    [w, e, p00 + WATER_KG * WATER_KG + v, p01, p11 + DRIFT_KCAL * DRIFT_KCAL]
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Refused {
    NoLoggedDay,
    FewWeighIns,
}

pub fn expenditure(e0: f64, sd: f64, today: i64, intake: &[(i64, f64)], ws: &[(i64, f64)]) -> Result<(f64, f64), Refused> {
    let since = today.wrapping_sub(WINDOW);
    let mut eaten = Vec::new();
    for &(d, k) in intake {
        if d >= since {
            eaten.push((d, k));
        }
    }
    let mut weighed = 0;
    for &(d, _) in ws {
        if d >= since {
            weighed += 1;
        }
    }
    if eaten.is_empty() {
        return Err(Refused::NoLoggedDay);
    }
    if weighed < 2 {
        return Err(Refused::FewWeighIns);
    }
    let unknown = {
        let spread = if eaten.len() < 7 {
            UNKNOWN_KCAL
        } else {
            let n = eaten.len() as f64;
            let mut sum = 0.0;
            for &(_, k) in &eaten {
                sum += k;
            }
            let m = sum / n;
            let mut sq = 0.0;
            for &(_, k) in &eaten {
                sq += (k - m) * (k - m);
            }
            (sq / n).sqrt()
        };
        let t = spread / KCAL_PER_KG;
        t * t
    };
    let Some(&(d0, z0)) = ws.first() else { return Err(Refused::FewWeighIns) };
    let mut s: Belief = [z0, e0, 0.0, 0.0, sd * sd];
    let mut seen = d0.wrapping_sub(WINDOW + 1);
    let (mut wi, mut lo, mut hi) = (0, 0, 0);
    let mut d = d0;
    loop {
        while ws.get(wi).is_some_and(|&(dw, _)| dw < d) {
            wi += 1;
        }
        if let Some(&(dw, z)) = ws.get(wi) {
            if dw == d {
                s = weigh_step(d.wrapping_sub(seen) > WINDOW, z, s);
                seen = d;
            }
        }
        if d >= today {
            break;
        }
        while intake.get(lo).is_some_and(|&(dl, _)| dl < d - 14) {
            lo += 1;
        }
        while intake.get(hi).is_some_and(|&(dh, _)| dh <= d + 14) {
            hi += 1;
        }
        let (mut sum, mut n, mut own) = (0.0, 0usize, None);
        for &(dl, k) in intake.get(lo..hi).unwrap_or(&[]) {
            sum += k;
            n += 1;
            if dl == d {
                own = Some(k);
            }
        }
        s = match own {
            Some(k) => ate_step(k, 0.0, s),
            None if n == 0 => unlogged_step(unknown, s),
            None => ate_step(sum / n as f64, unknown, s),
        };
        d += 1;
    }
    let spent = s[1];
    Ok((spent, (recent(today, &eaten) - spent) / KCAL_PER_KG))
}

pub fn first_guess(sex: Option<Sex>, born: Option<i64>, cm: Option<f64>, training: Option<Training>, d: i64, kg: f64) -> (f64, f64) {
    match (sex, born, cm) {
        (Some(s), Some(born), Some(cm)) => {
            let age = d.wrapping_sub(born) as f64 / 365.25;
            let rmr = 10.0 * kg + 6.25 * cm - 5.0 * age + if matches!(s, Sex::Male) { 5.0 } else { -161.0 };
            let level = match training {
                Some(Training::Neither) => 1.45,
                Some(Training::Both) => 1.7,
                _ => 1.55,
            };
            let e = rmr * level;
            (e, 0.15 * e)
        }
        _ => (32.0 * kg, 0.25 * 32.0 * kg),
    }
}

pub fn round_away(x: f64) -> i64 {
    let r = (x.abs() + 0.5 + 1e-9).floor() as i64;
    if x < 0.0 { r.wrapping_neg() } else { r }
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum NoTargets {
    NoRate,
    NoProtein,
    NoFat,
    NothingToEat,
}

pub fn targets_for(g: Goal, rate: Option<f64>, prot: Option<f64>, fat_pct: Option<f64>, floor: Option<i64>, kg: f64, e: f64) -> Result<(i64, i64, i64, i64), NoTargets> {
    let change = match (g, rate) {
        (Goal::Maintain, _) => 0.0,
        (_, None) => return Err(NoTargets::NoRate),
        (Goal::Lose, Some(r)) => -(r * KCAL_PER_KG / 7.0),
        (Goal::Gain, Some(r)) => r * KCAL_PER_KG / 7.0,
    };
    let Some(per_kg) = prot else { return Err(NoTargets::NoProtein) };
    let Some(f) = fat_pct else { return Err(NoTargets::NoFat) };
    let k = round_away(e + change);
    let kcal = match floor {
        Some(fl) if fl > k => fl,
        _ => k,
    };
    if kcal <= 0 {
        return Err(NoTargets::NothingToEat);
    }
    let p = round_away(per_kg * kg);
    let left = kcal.wrapping_sub(p.wrapping_mul(4));
    let fat = round_away(hmin(kcal as f64 * f / 100.0, left.max(0) as f64) / 9.0);
    let carbs = round_away(left.wrapping_sub(fat.wrapping_mul(9)) as f64 / 4.0).max(0);
    Ok((kcal, p, carbs, fat))
}

pub fn personal_floor(lean: f64, kg: f64) -> i64 {
    round_away(4.0 * 1.75 * lean + 9.0 * 0.5 * kg + 4.0 * 130.0)
}

fn lean_bf(sex: Option<Sex>, bf: f64) -> f64 {
    bf - if matches!(sex, Some(Sex::Female)) { 8.0 } else { 0.0 }
}

pub fn cut_ceiling(sex: Option<Sex>, bf: Option<f64>) -> f64 {
    match (sex, bf) {
        (Some(_), Some(bf)) => {
            let lean = lean_bf(sex, bf);
            if lean >= 20.0 {
                1.0
            } else if lean >= 15.0 {
                0.7
            } else {
                0.5
            }
        }
        _ => 1.0,
    }
}

const PACE: [(f64, f64); 4] = [(10.0, 0.4), (15.0, 0.5), (20.0, 0.7), (25.0, 0.9)];

pub fn pace_by_body_fat(sex: Option<Sex>, bf: Option<f64>) -> f64 {
    let Some(bf) = bf else { return 0.7 };
    let lean = lean_bf(sex, bf);
    let mut last = (0.0, 0.0);
    for (i, &(x1, y1)) in PACE.iter().enumerate() {
        if i > 0 {
            let (x0, y0) = last;
            if lean <= x0 {
                return y0;
            }
            if lean < x1 {
                return y0 + (y1 - y0) * (lean - x0) / (x1 - x0);
            }
        }
        last = (x1, y1);
    }
    last.1
}

pub fn eased_rate(sex: Option<Sex>, rate: Option<f64>, start: Option<f64>, now: Option<f64>) -> f64 {
    let p = pace_by_body_fat(sex, now);
    match rate {
        Some(r) => r * p / pace_by_body_fat(sex, start),
        None => p,
    }
}

pub fn eased(sex: Option<Sex>, rate: Option<f64>, start: Option<f64>, now: Option<f64>) -> f64 {
    if start.is_some() && now.is_some() {
        eased_rate(sex, rate, start, now)
    } else {
        match rate {
            Some(r) => r,
            None => pace_by_body_fat(sex, None),
        }
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Side {
    CutWeight,
    CutFat,
    BulkWeight,
    BulkFat,
}

pub fn wrong_side(g: Goal, kg: Option<f64>, bf: Option<f64>, now: Option<(f64, Option<f64>)>) -> Option<Side> {
    let (t, f) = now?;
    let fat = |under: bool| match (bf, f) {
        (Some(b), Some(fb)) => if under { b >= fb } else { b <= fb },
        _ => false,
    };
    match g {
        Goal::Lose if kg.is_some_and(|k| k >= t) => Some(Side::CutWeight),
        Goal::Lose if fat(true) => Some(Side::CutFat),
        Goal::Gain if kg.is_some_and(|k| k <= t) => Some(Side::BulkWeight),
        Goal::Gain if fat(false) => Some(Side::BulkFat),
        _ => None,
    }
}

#[allow(clippy::too_many_arguments)]
pub fn warnings(g: Goal, training: Option<Training>, experience: Option<Experience>, pct: Option<f64>, bf: Option<f64>, sex: Option<Sex>, e: f64, kcal: i64, carbs: i64, fat: i64) -> u8 {
    let fast_cut = matches!(g, Goal::Lose) && pct.is_some_and(|r| r > cut_ceiling(sex, bf));
    let deep = matches!(training, Some(Training::Lifting) | Some(Training::Both)) && e - kcal as f64 > 500.0;
    let fast_bulk = matches!(g, Goal::Gain) && pct.is_some_and(|r| r > bulk_ceiling(experience) as f64 / 1000.0);
    let low_fat = fat.wrapping_mul(9).wrapping_mul(5) < kcal;
    (fast_cut as u8) | (deep as u8) << 1 | (fast_bulk as u8) << 2 | (low_fat as u8) << 3 | ((carbs == 0) as u8) << 4
}

struct Rng(u64);
impl Rng {
    fn below(&mut self, n: u64) -> u64 {
        self.0 = self.0.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        (self.0 >> 33) % n
    }
}

struct Person {
    sex: Option<Sex>,
    born: Option<i64>,
    cm: Option<f64>,
    training: Option<Training>,
    experience: Option<Experience>,
    goal: Goal,
    rate: Option<f64>,
    prot: Option<f64>,
    fat: Option<f64>,
    floor: Option<i64>,
    bf_start: Option<f64>,
    bf_now: Option<f64>,
    typical: Option<f64>,
    start: i64,
}

fn person(r: &mut Rng, d0: i64) -> Person {
    let sex = match r.below(3) { 0 => None, 1 => Some(Sex::Male), _ => Some(Sex::Female) };
    let born = if r.below(4) == 0 { None } else { Some(d0 - 365 * (20 + r.below(40) as i64)) };
    let cm = if r.below(4) == 0 { None } else { Some(150.0 + r.below(50) as f64) };
    let training = match r.below(5) {
        0 => None,
        1 => Some(Training::Lifting),
        2 => Some(Training::Cardio),
        3 => Some(Training::Both),
        _ => Some(Training::Neither),
    };
    let experience = match r.below(4) {
        0 => None,
        1 => Some(Experience::Beginner),
        2 => Some(Experience::Intermediate),
        _ => Some(Experience::Experienced),
    };
    let goal = match r.below(3) { 0 => Goal::Lose, 1 => Goal::Maintain, _ => Goal::Gain };
    let rate = if r.below(10) == 0 { None } else { Some((2 + r.below(8)) as f64 / 8.0) };
    let prot = if r.below(20) == 0 { None } else { Some((16 + r.below(10)) as f64 / 10.0) };
    let fat = if r.below(20) == 0 { None } else { Some(25.0 + r.below(15) as f64) };
    let floor = if r.below(2) == 0 { None } else { Some(1200 + r.below(400) as i64) };
    let bf_start = if r.below(3) == 0 { None } else { Some(12.0 + r.below(20) as f64) };
    let bf_now = match bf_start { None => None, Some(b) => Some(b - r.below(4) as f64) };
    let typical = if r.below(5) == 0 { None } else { Some(1800.0 + r.below(800) as f64) };
    let start = d0 + r.below(60) as i64;
    Person { sex, born, cm, training, experience, goal, rate, prot, fat, floor, bf_start, bf_now, typical, start }
}

struct Logged {
    day: i64,
    kcal: f64,
    mark: Option<Mark>,
    n: i64,
    unknown: i64,
}

const DAYS: i64 = 150;
const ASKED: i64 = 30;

#[derive(Default)]
struct Totals {
    answered: u64,
    no_logged_day: u64,
    few_weigh_ins: u64,
    no_targets: [u64; 4],
    sum: i64,
    warn: u64,
    bits: u64,
}

fn one(r: &mut Rng, t: &mut Totals) {
    let d0 = 700000 + r.below(1000) as i64;
    let p = person(r, d0);
    let mut days: Vec<Logged> = Vec::new();
    let mut logs: Vec<(i64, f64)> = Vec::new();
    let mut ws: Vec<(i64, f64)> = Vec::new();
    let mut w = 55.0 + r.below(50) as f64;
    for i in 0..DAYS {
        let d = d0 + i;
        if r.below(10) < 8 {
            let kcal = 1200.0 + r.below(2000) as f64;
            let mark = match r.below(20) { 0 => Some(Mark::Partial), 1 => Some(Mark::Complete), _ => None };
            let n = 1 + r.below(6) as i64;
            let unknown = if r.below(25) == 0 { 1 } else { 0 };
            days.push(Logged { day: d, kcal, mark, n, unknown });
            logs.push((d, kcal));
        }
        if r.below(10) < 6 {
            w += (r.below(201) as f64 - 100.0) / 200.0;
            ws.push((d, w));
        }
    }
    let mut intake: Vec<(i64, f64)> = Vec::new();
    for l in &days {
        let typical = typical_on(p.start, p.typical, &logs, l.day);
        if let Some(k) = counted_kcal(typical, l.mark, Some(l.kcal), l.n, l.unknown) {
            intake.push((l.day, k));
        }
    }
    for today in d0 + DAYS - ASKED..d0 + DAYS {
        let eaten: Vec<(i64, f64)> = intake.iter().filter(|&&(d, _)| d <= today).copied().collect();
        let weighed: Vec<(i64, f64)> = ws.iter().filter(|&&(d, _)| d <= today).copied().collect();
        let kg = weighed.last().map_or(70.0, |&(_, z)| z);
        let (e0, sd) = first_guess(p.sex, p.born, p.cm, p.training, today, kg);
        match expenditure(e0, sd, today, &eaten, &weighed) {
            Err(Refused::NoLoggedDay) => t.no_logged_day += 1,
            Err(Refused::FewWeighIns) => t.few_weigh_ins += 1,
            Ok((spent, pace)) => {
                t.answered += 1;
                t.bits = t.bits.wrapping_mul(31).wrapping_add(spent.to_bits() ^ pace.to_bits());
                let pct = match p.goal {
                    Goal::Lose => Some(eased(p.sex, p.rate, p.bf_start, p.bf_now)),
                    _ => p.rate,
                };
                let rate_kg = pct.map(|r| r * kg / 100.0);
                let lean = kg * (1.0 - p.bf_now.unwrap_or(20.0) / 100.0);
                match targets_for(p.goal, rate_kg, p.prot, p.fat, p.floor, lean, spent) {
                    Ok((kcal, prot, carbs, fat)) => {
                        t.sum += kcal + prot + carbs + fat;
                        t.warn += warnings(p.goal, p.training, p.experience, pct, p.bf_now, p.sex, spent, kcal, carbs, fat) as u64;
                    }
                    Err(e) => t.no_targets[e as usize] += 1,
                }
            }
        }
    }
}

fn main() {
    let n: u64 = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(1000);
    let mut r = Rng(42);
    let mut t = Totals::default();
    for _ in 0..n {
        one(&mut r, &mut t);
    }
    println!(
        "people={} answered={} no_logged_day={} few_weigh_ins={} no_targets={},{},{},{} sum={} warn={} bits={}",
        n, t.answered, t.no_logged_day, t.few_weigh_ins, t.no_targets[0], t.no_targets[1], t.no_targets[2], t.no_targets[3], t.sum, t.warn, t.bits
    );
}
