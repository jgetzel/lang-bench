// n-queens with lists: all solutions, built row by row as cons lists that share their tails. Ported from Koka's
// test/bench/haskell/nqueens.hs.
using System;

sealed class Cons<T> {
  public readonly T Head; public readonly Cons<T> Tail;
  public Cons(T head, Cons<T> tail) { Head = head; Tail = tail; }
}

static class NQueens {
  static bool Safe(int queen, int diag, Cons<int> xs) {
    for (; xs != null; xs = xs.Tail, diag++) {
      int q = xs.Head;
      if (queen == q || queen == q + diag || queen == q - diag) return false;
    }
    return true;
  }

  static Cons<Cons<int>> AppendSafe(int k, Cons<int> soln, Cons<Cons<int>> solns) {
    for (; k > 0; k--)
      if (Safe(k, 1, soln)) solns = new Cons<Cons<int>>(new Cons<int>(k, soln), solns);
    return solns;
  }

  static Cons<Cons<int>> Extend(int n, Cons<Cons<int>> acc, Cons<Cons<int>> solns) {
    for (; solns != null; solns = solns.Tail) acc = AppendSafe(n, solns.Head, acc);
    return acc;
  }

  static Cons<Cons<int>> FindSolutions(int n, int k) =>
    k == 0 ? new Cons<Cons<int>>(null, null) : Extend(n, null, FindSolutions(n, k - 1));

  static void Main(string[] args) {
    int n = args.Length > 0 ? int.Parse(args[0]) : 13;
    int count = 0;
    for (var s = FindSolutions(n, n); s != null; s = s.Tail) count++;
    Console.WriteLine(count);
  }
}
