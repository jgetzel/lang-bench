// Symbolic derivative. Ported from Koka's test/bench/haskell/deriv.hs: sealed classes and pattern matching.
using System;

abstract class Expr { }
sealed class Val : Expr { public readonly long N; public Val(long n) { N = n; } }
sealed class Var : Expr { public readonly string Name; public Var(string name) { Name = name; } }
sealed class Add : Expr { public readonly Expr F, G; public Add(Expr f, Expr g) { F = f; G = g; } }
sealed class Mul : Expr { public readonly Expr F, G; public Mul(Expr f, Expr g) { F = f; G = g; } }
sealed class Pow : Expr { public readonly Expr F, G; public Pow(Expr f, Expr g) { F = f; G = g; } }
sealed class Ln : Expr { public readonly Expr F; public Ln(Expr f) { F = f; } }

static class Deriv {
  static long Pown(long a, long n) {
    if (n == 0) return 1;
    if (n == 1) return a;
    long b = Pown(a, n / 2);
    return b * b * (n % 2 == 0 ? 1 : a);
  }

  static Expr MkAdd(Expr f, Expr g) => (f, g) switch {
    (Val a, Val b) => new Val(a.N + b.N),
    (Val { N: 0 }, _) => g,
    (_, Val { N: 0 }) => f,
    (_, Val) => MkAdd(g, f),
    (Val a, Add { F: Val m } s) => MkAdd(new Val(a.N + m.N), s.G),
    (_, Add { F: Val m } s) => MkAdd(m, MkAdd(f, s.G)),
    (Add s, _) => MkAdd(s.F, MkAdd(s.G, g)),
    _ => new Add(f, g),
  };

  static Expr MkMul(Expr f, Expr g) => (f, g) switch {
    (Val a, Val b) => new Val(a.N * b.N),
    (Val { N: 0 }, _) => new Val(0),
    (_, Val { N: 0 }) => new Val(0),
    (Val { N: 1 }, _) => g,
    (_, Val { N: 1 }) => f,
    (_, Val) => MkMul(g, f),
    (Val a, Mul { F: Val m } s) => MkMul(new Val(a.N * m.N), s.G),
    (_, Mul { F: Val m } s) => MkMul(m, MkMul(f, s.G)),
    (Mul s, _) => MkMul(s.F, MkMul(s.G, g)),
    _ => new Mul(f, g),
  };

  static Expr MkPow(Expr f, Expr g) => (f, g) switch {
    (Val a, Val b) => new Val(Pown(a.N, b.N)),
    (_, Val { N: 0 }) => new Val(1),
    (_, Val { N: 1 }) => f,
    (Val { N: 0 }, _) => new Val(0),
    _ => new Pow(f, g),
  };

  static Expr MkLn(Expr f) => f is Val { N: 1 } ? new Val(0) : new Ln(f);

  static Expr D(string x, Expr e) => e switch {
    Val => new Val(0),
    Var v => new Val(v.Name == x ? 1 : 0),
    Add a => MkAdd(D(x, a.F), D(x, a.G)),
    Mul m => MkAdd(MkMul(m.F, D(x, m.G)), MkMul(m.G, D(x, m.F))),
    Pow p => MkMul(MkPow(p.F, p.G), MkAdd(MkMul(MkMul(p.G, D(x, p.F)), MkPow(p.F, new Val(-1))), MkMul(MkLn(p.F), D(x, p.G)))),
    Ln l => MkMul(D(x, l.F), MkPow(l.F, new Val(-1))),
    _ => throw new InvalidOperationException(),
  };

  static long Count(Expr e) => e switch {
    Add a => Count(a.F) + Count(a.G),
    Mul m => Count(m.F) + Count(m.G),
    Pow p => Count(p.F) + Count(p.G),
    Ln l => Count(l.F),
    _ => 1,
  };

  static void Main(string[] args) {
    int n = args.Length > 0 ? int.Parse(args[0]) : 10;
    Expr x = new Var("x");
    Expr f = MkPow(x, x);
    for (int i = 1; i <= n; i++) {
      f = D("x", f);
      Console.WriteLine($"{i} count: {Count(f)}");
    }
  }
}
