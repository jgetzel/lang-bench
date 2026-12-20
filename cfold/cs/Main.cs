// Constant folding: build an expression of depth N, reassociate it to the right, fold constants, evaluate before and after.
// Ported from Koka's test/bench/haskell/cfold.hs: sealed classes and pattern matching.
using System;

abstract class Expr { }
sealed class Var : Expr { public readonly long V; public Var(long v) { V = v; } }
sealed class Val : Expr { public readonly long V; public Val(long v) { V = v; } }
sealed class Add : Expr { public readonly Expr L, R; public Add(Expr l, Expr r) { L = l; R = r; } }
sealed class Mul : Expr { public readonly Expr L, R; public Mul(Expr l, Expr r) { L = l; R = r; } }

static class CFold {
  static Expr MkExpr(long n, long v) =>
    n == 0 ? (v == 0 ? new Var(1) : new Val(v)) : new Add(MkExpr(n - 1, v + 1), MkExpr(n - 1, Math.Max(v - 1, 0)));

  static Expr AppendAdd(Expr e1, Expr e3) => e1 is Add a ? new Add(a.L, AppendAdd(a.R, e3)) : new Add(e1, e3);
  static Expr AppendMul(Expr e1, Expr e3) => e1 is Mul m ? new Mul(m.L, AppendMul(m.R, e3)) : new Mul(e1, e3);

  static Expr Reassoc(Expr e) => e switch {
    Add a => AppendAdd(Reassoc(a.L), Reassoc(a.R)),
    Mul m => AppendMul(Reassoc(m.L), Reassoc(m.R)),
    _ => e,
  };

  static Expr ConstFolding(Expr e) => e switch {
    Add s => (ConstFolding(s.L), ConstFolding(s.R)) switch {
      (Val a, Val b) => new Val(a.V + b.V),
      (Val a, Add { R: Val b } t) => new Add(new Val(a.V + b.V), t.L),
      (Val a, Add { L: Val b } t) => new Add(new Val(a.V + b.V), t.R),
      var (e1, e2) => new Add(e1, e2),
    },
    Mul s => (ConstFolding(s.L), ConstFolding(s.R)) switch {
      (Val a, Val b) => new Val(a.V * b.V),
      (Val a, Mul { R: Val b } t) => new Mul(new Val(a.V * b.V), t.L),
      (Val a, Mul { L: Val b } t) => new Mul(new Val(a.V * b.V), t.R),
      var (e1, e2) => new Mul(e1, e2),
    },
    _ => e,
  };

  static long Eval(Expr e) => e switch {
    Val v => v.V,
    Add a => Eval(a.L) + Eval(a.R),
    Mul m => Eval(m.L) * Eval(m.R),
    _ => 0,
  };

  static void Main(string[] args) {
    int n = args.Length > 0 ? int.Parse(args[0]) : 20;
    Expr e = MkExpr(n, 1);
    long v1 = Eval(e);
    long v2 = Eval(ConstFolding(Reassoc(e)));
    Console.WriteLine($"{v1} {v2}");
  }
}
