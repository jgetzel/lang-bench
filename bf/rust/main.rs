// Brainfuck interpreter: parse the program file into a tree of operations, run it on a growing tape of ints, print the
// checksum of what it printed. The design of kostya/benchmarks brainfuck/bf.rs (its quiet mode), without its start/stop
// notification over a socket and its self-test.
enum Op { Inc(i32), Move(isize), Print, Loop(Vec<Op>) }
use Op::*;

fn parse(it: &mut impl Iterator<Item = u8>) -> Vec<Op> {
    let mut ops = Vec::new();
    while let Some(c) = it.next() {
        ops.push(match c {
            b'+' => Inc(1),
            b'-' => Inc(-1),
            b'>' => Move(1),
            b'<' => Move(-1),
            b'.' => Print,
            b'[' => Loop(parse(it)),
            b']' => break,
            _ => continue,
        });
    }
    ops
}

struct Machine { tape: Vec<i32>, pos: usize, sum1: i32, sum2: i32 }

fn eval(ops: &[Op], m: &mut Machine) {
    for op in ops {
        match op {
            Inc(n) => m.tape[m.pos] += n,
            Move(n) => {
                m.pos = (m.pos as isize + n) as usize;
                if m.pos >= m.tape.len() { m.tape.resize(m.tape.len() * 2, 0); }
            }
            Loop(body) => while m.tape[m.pos] != 0 { eval(body, m); },
            Print => {
                m.sum1 = (m.sum1 + m.tape[m.pos]) % 255;
                m.sum2 = (m.sum2 + m.sum1) % 255;
            }
        }
    }
}

fn main() {
    let path = std::env::args().nth(1).expect("usage: bf FILE");
    let code = std::fs::read(&path).expect("cannot read the program");
    let ops = parse(&mut code.into_iter());
    let mut m = Machine { tape: vec![0], pos: 0, sum1: 0, sum2: 0 };
    eval(&ops, &mut m);
    println!("Output checksum: {}", (m.sum2 << 8) | m.sum1);
}
