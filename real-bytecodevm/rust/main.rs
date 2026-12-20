// Rust port of ../lean/BytecodeVM.lean: same compiler, same VM, same three generated programs, same output.

#[derive(Clone, Copy)]
enum Instr {
    Push(i64),
    Load(usize),
    Store(usize),
    Add,
    Sub,
    Mul,
    Lt,
    Eq,
    Jmp(usize),
    Jz(usize),
    Print,
    Halt,
}

enum Expr {
    Lit(i64),
    Var(String),
    Bin(String, Box<Expr>, Box<Expr>),
}

enum Stmt {
    Assign(String, Expr),
    While(Expr, Vec<Stmt>),
    If(Expr, Vec<Stmt>, Vec<Stmt>),
    Print(Expr),
}

#[derive(Default)]
struct Compiler {
    code: Vec<Instr>,
    vars: Vec<(String, usize)>,
}

impl Compiler {
    fn emit(&mut self, i: Instr) -> usize {
        self.code.push(i);
        self.code.len() - 1
    }
    fn slot_of(&mut self, x: &str) -> usize {
        if let Some((_, k)) = self.vars.iter().find(|(v, _)| v == x) {
            return *k;
        }
        let k = self.vars.len();
        self.vars.push((x.to_string(), k));
        k
    }
    fn patch(&mut self, at: usize, t: usize) {
        self.code[at] = match self.code[at] {
            Instr::Jmp(_) => Instr::Jmp(t),
            Instr::Jz(_) => Instr::Jz(t),
            i => i,
        };
    }
    fn expr(&mut self, e: &Expr) {
        match e {
            Expr::Lit(n) => {
                self.emit(Instr::Push(*n));
            }
            Expr::Var(x) => {
                let k = self.slot_of(x);
                self.emit(Instr::Load(k));
            }
            Expr::Bin(op, a, b) => {
                self.expr(a);
                self.expr(b);
                self.emit(match op.as_str() {
                    "+" => Instr::Add,
                    "-" => Instr::Sub,
                    "*" => Instr::Mul,
                    "<" => Instr::Lt,
                    _ => Instr::Eq,
                });
            }
        }
    }
    fn stmt(&mut self, s: &Stmt) {
        match s {
            Stmt::Assign(x, e) => {
                self.expr(e);
                let k = self.slot_of(x);
                self.emit(Instr::Store(k));
            }
            Stmt::Print(e) => {
                self.expr(e);
                self.emit(Instr::Print);
            }
            Stmt::While(c, body) => {
                let top = self.code.len();
                self.expr(c);
                let j = self.emit(Instr::Jz(0));
                for s in body {
                    self.stmt(s);
                }
                self.emit(Instr::Jmp(top));
                self.patch(j, self.code.len());
            }
            Stmt::If(c, t, e) => {
                self.expr(c);
                let j = self.emit(Instr::Jz(0));
                for s in t {
                    self.stmt(s);
                }
                let j2 = self.emit(Instr::Jmp(0));
                self.patch(j, self.code.len());
                for s in e {
                    self.stmt(s);
                }
                self.patch(j2, self.code.len());
            }
        }
    }
}

fn compile(prog: &[Stmt]) -> (Vec<Instr>, usize) {
    let mut c = Compiler::default();
    for s in prog {
        c.stmt(s);
    }
    c.emit(Instr::Halt);
    (c.code, c.vars.len())
}

struct VM {
    pc: usize,
    stack: Vec<i64>,
    regs: Vec<i64>,
    out: i64,
    steps: u64,
}

fn run(code: &[Instr], nregs: usize) -> VM {
    let mut vm = VM { pc: 0, stack: Vec::new(), regs: vec![0; nregs], out: 0, steps: 0 };
    for _ in 0..400000000u64 {
        vm.steps += 1;
        match code[vm.pc] {
            Instr::Push(n) => {
                vm.stack.push(n);
                vm.pc += 1;
            }
            Instr::Load(k) => {
                vm.stack.push(vm.regs[k]);
                vm.pc += 1;
            }
            Instr::Store(k) => {
                vm.regs[k] = vm.stack.pop().unwrap();
                vm.pc += 1;
            }
            ins @ (Instr::Add | Instr::Sub | Instr::Mul | Instr::Lt | Instr::Eq) => {
                let b = vm.stack.pop().unwrap();
                let a = vm.stack.pop().unwrap();
                let r = match ins {
                    Instr::Add => a + b,
                    Instr::Sub => a - b,
                    Instr::Mul => a * b,
                    Instr::Lt => (a < b) as i64,
                    _ => (a == b) as i64,
                };
                vm.stack.push(r);
                vm.pc += 1;
            }
            Instr::Jmp(t) => vm.pc = t,
            Instr::Jz(t) => {
                let v = vm.stack.pop().unwrap();
                vm.pc = if v == 0 { t } else { vm.pc + 1 };
            }
            Instr::Print => {
                let v = vm.stack.pop().unwrap();
                vm.out = (vm.out * 31 + v).rem_euclid(1000000007);
                vm.pc += 1;
            }
            Instr::Halt => break,
        }
    }
    vm
}

fn lit(n: i64) -> Expr { Expr::Lit(n) }
fn var(x: &str) -> Expr { Expr::Var(x.to_string()) }
fn bin(op: &str, a: Expr, b: Expr) -> Expr { Expr::Bin(op.to_string(), Box::new(a), Box::new(b)) }
fn assign(x: &str, e: Expr) -> Stmt { Stmt::Assign(x.to_string(), e) }

fn sum_prog(n: i64) -> Vec<Stmt> {
    vec![
        assign("i", lit(0)),
        assign("s", lit(0)),
        Stmt::While(
            bin("<", var("i"), lit(n)),
            vec![
                assign("s", bin("+", var("s"), bin("*", var("i"), var("i")))),
                Stmt::If(bin("<", var("s"), lit(1000000)), vec![], vec![assign("s", bin("-", var("s"), lit(999983)))]),
                assign("i", bin("+", var("i"), lit(1))),
            ],
        ),
        Stmt::Print(var("s")),
    ]
}

fn fib_prog(n: i64) -> Vec<Stmt> {
    vec![
        assign("a", lit(0)),
        assign("b", lit(1)),
        assign("k", lit(0)),
        Stmt::While(
            bin("<", var("k"), lit(n)),
            vec![
                assign("t", bin("+", var("a"), var("b"))),
                Stmt::If(bin("<", var("t"), lit(1000000007)), vec![], vec![assign("t", bin("-", var("t"), lit(1000000007)))]),
                assign("a", var("b")),
                assign("b", var("t")),
                Stmt::Print(var("a")),
                assign("k", bin("+", var("k"), lit(1))),
            ],
        ),
    ]
}

fn nested_prog(m: i64) -> Vec<Stmt> {
    vec![
        assign("i", lit(0)),
        assign("c", lit(0)),
        Stmt::While(
            bin("<", var("i"), lit(m)),
            vec![
                assign("j", lit(0)),
                Stmt::While(
                    bin("<", var("j"), lit(40)),
                    vec![
                        Stmt::If(
                            bin("<", bin("*", var("j"), var("j")), var("i")),
                            vec![assign("c", bin("+", var("c"), lit(1)))],
                            vec![],
                        ),
                        assign("j", bin("+", var("j"), lit(1))),
                    ],
                ),
                assign("i", bin("+", var("i"), lit(1))),
            ],
        ),
        Stmt::Print(var("c")),
    ]
}

fn main() {
    let n: i64 = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(300000);
    let mut h: i64 = 7;
    let mut steps = 0;
    for p in [sum_prog(n), fib_prog(n), nested_prog(n / 20)] {
        let (code, nregs) = compile(&p);
        let vm = run(&code, nregs);
        h = (h * 131 + vm.out + vm.regs.iter().sum::<i64>()).rem_euclid(1000000007);
        steps += vm.steps;
    }
    println!("{} {}", h, steps);
}
