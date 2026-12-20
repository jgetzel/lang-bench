use std::env;

type Mat = [[f64; 4]; 4];

fn mul(a: Mat, b: Mat) -> Mat {
    let mut r = [[0.0; 4]; 4];
    for i in 0..4 {
        for j in 0..4 {
            r[i][j] = a[i][0] * b[0][j] + a[i][1] * b[1][j] + a[i][2] * b[2][j] + a[i][3] * b[3][j];
        }
    }
    r
}

fn rot(c: f64, s: f64, p: usize, q: usize) -> Mat {
    let mut r = [[0.0; 4]; 4];
    for i in 0..4 {
        for j in 0..4 {
            r[i][j] = if i == p && j == p {
                c
            } else if i == q && j == q {
                c
            } else if i == p && j == q {
                -s
            } else if i == q && j == p {
                s
            } else if i == j {
                1.0
            } else {
                0.0
            };
        }
    }
    r
}

fn norm(mut a: Mat) -> Mat {
    let r = a[0];
    let s = 1.0 / (r[0] * r[0] + r[1] * r[1] + r[2] * r[2] + r[3] * r[3]).sqrt();
    for row in a.iter_mut() {
        for x in row.iter_mut() {
            *x *= s;
        }
    }
    a
}

fn main() {
    let n: u64 = env::args().nth(1).and_then(|a| a.parse().ok()).unwrap_or(100);
    let rots = [rot(0.6, 0.8, 0, 1), rot(0.28, 0.96, 1, 2), rot(0.8, 0.6, 2, 3)];
    let mut p = [[0.0; 4]; 4];
    for i in 0..4 {
        for j in 0..4 {
            p[i][j] = (i * 4 + j + 1) as f64;
        }
    }
    for i in 0..n {
        p = norm(mul(p, rots[(i % 3) as usize]));
    }
    let mut s = 0.0;
    for row in p.iter() {
        for x in row.iter() {
            s = s + x;
        }
    }
    println!("{}", s.to_bits());
}
