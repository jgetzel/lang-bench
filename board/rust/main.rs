use std::env;

const E: u8 = 0;
const X: u8 = 1;
const O: u8 = 2;

#[derive(Clone, Copy)]
struct Board([u8; 9]);

fn wins(b: Board, c: u8) -> bool {
    let s = b.0;
    (s[0] == c && s[1] == c && s[2] == c) || (s[3] == c && s[4] == c && s[5] == c)
        || (s[6] == c && s[7] == c && s[8] == c) || (s[0] == c && s[3] == c && s[6] == c)
        || (s[1] == c && s[4] == c && s[7] == c) || (s[2] == c && s[5] == c && s[8] == c)
        || (s[0] == c && s[4] == c && s[8] == c) || (s[2] == c && s[4] == c && s[6] == c)
}

fn search(b: Board, turn: u8, free: u32) -> (i64, i64) {
    if free == 0 {
        return (0, 1);
    }
    if wins(b, X) {
        return (1, 1);
    }
    if wins(b, O) {
        return (-1, 1);
    }
    let mut best: i64 = if turn == X { -2 } else { 2 };
    let mut n: i64 = 1;
    for i in 0..9 {
        if b.0[i] == E {
            let mut nb = b;
            nb.0[i] = turn;
            let (s, m) = search(nb, if turn == X { O } else { X }, free - 1);
            best = if turn == X { best.max(s) } else { best.min(s) };
            n += m;
        }
    }
    (best, n)
}

fn main() {
    let n: u64 = env::args().nth(1).and_then(|a| a.parse().ok()).unwrap_or(9);
    let mut score: i64 = 0;
    let mut visited: i64 = 0;
    for r in 0..n {
        let mut b = Board([E; 9]);
        b.0[(r % 9) as usize] = X;
        let (s, m) = search(b, O, 8);
        score += s;
        visited += m;
    }
    println!("{} {}", score, visited);
}
