#[derive(Clone)]
struct Facts {
    a: u64,
    b: u64,
    c: u64,
    fired: u64,
    errs: u64,
}

struct Rule {
    name: String,
    pred: Box<dyn Fn(&Facts) -> bool>,
    act: Box<dyn Fn(&Facts) -> Facts>,
}

fn mk_rules(m: u64) -> Vec<Rule> {
    (0..m)
        .map(|i| Rule {
            name: format!("r{i}"),
            pred: Box::new(move |f| (f.a + i) % (i + 2) == 0 || f.c % 7 == i % 7),
            act: match i % 3 {
                0 => Box::new(move |f| Facts { a: (f.a * 3 + i + 1) % 1000003, ..f.clone() }),
                1 => Box::new(move |f| Facts { b: f.b + f.a % 1000 + i, ..f.clone() }),
                _ => Box::new(move |f| Facts { c: (f.c + f.b + i) % 10007, ..f.clone() }),
            },
        })
        .collect()
}

fn step(rules: &[Rule], f: &mut Facts) -> Result<(), String> {
    for r in rules {
        if (r.pred)(f) {
            let mut g = (r.act)(f);
            g.fired = f.fired + 1;
            *f = g;
        }
        if f.b > 200000 {
            return Err(format!("overflow {}", r.name));
        }
    }
    Ok(())
}

fn main() {
    let n: u64 = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(1000);
    let rules = mk_rules(12);
    let mut f = Facts { a: 1, b: 0, c: 3, fired: 0, errs: 0 };
    for _ in 0..n {
        if let Err(e) = step(&rules, &mut f) {
            f.a %= 1000;
            f.b = 0;
            f.errs += 1;
            f.c += e.len() as u64;
        }
    }
    println!("{} {} {} {} {}", f.a, f.b, f.c, f.fired, f.errs);
}
