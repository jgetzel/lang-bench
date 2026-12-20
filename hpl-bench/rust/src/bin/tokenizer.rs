use std::hint::black_box;
use std::time::Instant;

struct Token {
    kind: u8,
    start: usize,
    stop: usize,
    val: u64,
}

fn next(buf: &[u8], mut pos: usize) -> Token {
    while pos < buf.len() && buf[pos] == 32 {
        pos += 1;
    }
    if pos >= buf.len() {
        return Token { kind: 0, start: pos, stop: pos, val: 0 };
    }
    let start = pos;
    let c = buf[pos];
    if c.is_ascii_lowercase() {
        let mut h: u64 = 7;
        while pos < buf.len() && buf[pos].is_ascii_lowercase() {
            h = h.wrapping_mul(31).wrapping_add(buf[pos] as u64);
            pos += 1;
        }
        Token { kind: 1, start, stop: pos, val: h }
    } else if c.is_ascii_digit() {
        let mut v: u64 = 0;
        while pos < buf.len() && buf[pos].is_ascii_digit() {
            v = v.wrapping_mul(10).wrapping_add((buf[pos] - 48) as u64);
            pos += 1;
        }
        Token { kind: 2, start, stop: pos, val: v }
    } else {
        Token { kind: 3, start, stop: pos + 1, val: c as u64 }
    }
}

fn lex(buf: &[u8]) -> u64 {
    let (mut pos, mut acc) = (0usize, 0u64);
    loop {
        let t = next(buf, pos);
        if t.kind == 0 {
            return acc;
        }
        acc = acc
            .wrapping_mul(1000003)
            .wrapping_add(t.val)
            .wrapping_add(t.kind as u64)
            .wrapping_add((t.stop - t.start) as u64);
        pos = t.stop;
    }
}

fn gen(n: usize) -> Vec<u8> {
    let mut b = Vec::with_capacity(n * 6);
    let mut x: u64 = 12345;
    for _ in 0..n {
        x = x.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        let r = x >> 33;
        let len = ((r >> 2) % 6 + 1) as usize;
        match r % 3 {
            0 => {
                for j in 0..len {
                    b.push(97 + ((r >> (3 + j)) % 26) as u8);
                }
                b.push(32);
            }
            1 => {
                for j in 0..len {
                    b.push(48 + ((r >> (3 + j)) % 10) as u8);
                }
                b.push(32);
            }
            _ => b.push(40 + ((r >> 3) % 8) as u8),
        }
    }
    b
}

fn main() {
    let n: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(2000000);
    let n = black_box(n);
    let buf = gen(n);
    let t0 = Instant::now();
    let sum = lex(black_box(&buf));
    let ns = t0.elapsed().as_nanos();
    println!("{} {}", black_box(sum), ns);
}
