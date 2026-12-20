use serde::{Deserialize, Serialize};
use serde_json::{json, Value};

#[derive(Serialize, Deserialize)]
struct Answer {
    url: String,
    status: u16,
    body: Value,
    reads: Option<Vec<String>>,
    hash: Option<String>,
}

#[derive(Serialize, Deserialize)]
struct Changes {
    applied: Vec<String>,
    seqs: Vec<i64>,
    cursor: i64,
    answers: Vec<Answer>,
}

#[derive(Serialize, Deserialize)]
struct Pull {
    since: i64,
    pending: Vec<String>,
    fresh: Vec<String>,
    watch: Vec<String>,
}

struct Rng(u64);
impl Rng {
    fn below(&mut self, n: u64) -> u64 {
        self.0 = self.0.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        (self.0 >> 33) % n
    }
}

const TABLES: [&str; 8] = ["foods", "entries", "weights", "days", "workouts", "sets", "programs", "targets"];
const NAMES: [&str; 6] = ["Oats", "Chicken, grilled", "Crème brûlée", "6\" sub", "Greek yogurt 2%", "Rice"];

fn uuid(r: &mut Rng) -> String {
    format!("{:08x}-{:04x}-4{:03x}-{:04x}-{:012x}", r.below(1 << 32), r.below(1 << 16), r.below(1 << 12), 0x8000 | r.below(1 << 14), r.below(1 << 48))
}

fn entry(r: &mut Rng) -> Value {
    let id = uuid(r);
    let name = NAMES[r.below(6) as usize];
    let kcal = r.below(10000) as f64 / 10.0;
    let qty = 1 + r.below(4);
    let day = format!("2024-{:02}-{:02}T{:02}:{:02}:00", 1 + r.below(12), 1 + r.below(28), r.below(24), r.below(60));
    let unit_g = if r.below(3) == 0 { Value::Null } else { json!(r.below(500)) };
    json!({ "id": id, "name": name, "kcal": kcal, "qty": qty, "eaten_at": day, "one_off": r.below(5) == 0, "unit_g": unit_g })
}

fn changes(r: &mut Rng, i: u64) -> Changes {
    let applied: Vec<String> = (0..r.below(6)).map(|_| uuid(r)).collect();
    let seqs = applied.iter().enumerate().map(|(k, _)| (i * 10 + k as u64) as i64).collect();
    let answers = (0..1 + r.below(4))
        .map(|_| {
            let url = format!("/api/{}?from={}", TABLES[r.below(8) as usize], r.below(30));
            if r.below(10) == 0 {
                return Answer { url, status: 400, body: json!({ "error": "a watched query is a GET under /api" }), reads: None, hash: None };
            }
            let body = Value::Array((0..r.below(20)).map(|_| entry(r)).collect());
            let reads = Some((0..1 + r.below(3)).map(|_| TABLES[r.below(8) as usize].to_string()).collect());
            Answer { url, status: 200, body, reads, hash: Some(r.below(1 << 62).to_string()) }
        })
        .collect();
    Changes { applied, seqs, cursor: i as i64 * 7, answers }
}

fn main() {
    let n: u64 = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(1000);
    let mut r = Rng(5);
    let (mut answers, mut entries, mut qty, mut kcal, mut seqs, mut reads, mut hashes, mut pending) = (0u64, 0u64, 0u64, 0f64, 0i64, 0u64, 0u64, 0u64);
    for i in 0..n {
        let p = Pull {
            since: i as i64,
            pending: (0..r.below(8)).map(|_| uuid(&mut r)).collect(),
            fresh: vec![format!("/api/days?from={}", r.below(30))],
            watch: (0..r.below(5)).map(|k| format!("{},foods /api/{}?from={}", TABLES[k as usize], TABLES[r.below(8) as usize], r.below(30))).collect(),
        };
        let back: Pull = serde_json::from_str(&serde_json::to_string(&p).unwrap()).unwrap();
        pending += back.pending.len() as u64 + back.watch.len() as u64 + back.since as u64;
        let c = changes(&mut r, i);
        let back: Changes = serde_json::from_str(&serde_json::to_string(&c).unwrap()).unwrap();
        seqs += back.seqs.iter().sum::<i64>() + back.cursor + back.applied.len() as i64;
        for a in &back.answers {
            answers += 1;
            reads += a.reads.as_ref().map_or(0, |v| v.len() as u64);
            hashes = hashes.wrapping_add(a.hash.as_ref().map_or(0, |h| h.parse::<u64>().unwrap()));
            if let Some(es) = a.body.as_array() {
                for e in es {
                    entries += 1;
                    qty += e["qty"].as_u64().unwrap();
                    kcal += e["kcal"].as_f64().unwrap();
                }
            }
        }
    }
    println!("pulls={} pending={} seqs={} answers={} reads={} hashes={} entries={} qty={} kcal10={}", n, pending, seqs, answers, reads, hashes, entries, qty, (kcal * 10.0).round() as i64);
}
