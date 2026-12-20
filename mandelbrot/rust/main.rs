// mandelbrot. Transliterated from the Benchmarks Game's plain C program mandelbrot.gcc-8 (../c/main.c); the Game's Rust entries are parallel or use SIMD types.
use std::io::{BufWriter, Write};

fn main() {
    let w: usize = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(200);
    let h = w;
    let (iter, limit) = (50, 2.0);
    let stdout = std::io::stdout();
    let mut out = BufWriter::new(stdout.lock());
    writeln!(out, "P4\n{} {}", w, h).unwrap();
    let (mut bit_num, mut byte_acc) = (0, 0u8);
    for y in 0..h {
        let ci = 2.0 * y as f64 / h as f64 - 1.0;
        for x in 0..w {
            let cr = 2.0 * x as f64 / w as f64 - 1.5;
            let (mut zr, mut zi, mut tr, mut ti) = (0.0, 0.0, 0.0, 0.0);
            let mut i = 0;
            while i < iter && tr + ti <= limit * limit {
                zi = 2.0 * zr * zi + ci;
                zr = tr - ti + cr;
                tr = zr * zr;
                ti = zi * zi;
                i += 1;
            }
            byte_acc <<= 1;
            if tr + ti <= limit * limit { byte_acc |= 1; }
            bit_num += 1;
            if bit_num == 8 {
                out.write_all(&[byte_acc]).unwrap();
                byte_acc = 0;
                bit_num = 0;
            } else if x == w - 1 {
                byte_acc <<= 8 - w % 8;
                out.write_all(&[byte_acc]).unwrap();
                byte_acc = 0;
                bit_num = 0;
            }
        }
    }
}
