// Red-black tree: N insertions, then a fold. Ported from Koka's test/bench/haskell/rbtree.hs: persistent, every insertion
// copies the path and the collector takes the old nodes.
using System;

sealed class Tree {
  public readonly bool Red; public readonly Tree Left, Right; public readonly long Key; public readonly bool Val;
  public Tree(bool red, Tree left, long key, bool val, Tree right) { Red = red; Left = left; Key = key; Val = val; Right = right; }
}

static class RbTree {
  static bool IsRed(Tree t) => t != null && t.Red;

  static Tree Balance1(long kv, bool vv, Tree t, Tree n) {
    if (n == null) return null;
    if (n.Left is { Red: true } l)
      return new Tree(true, new Tree(false, l.Left, l.Key, l.Val, l.Right), n.Key, n.Val, new Tree(false, n.Right, kv, vv, t));
    if (n.Right is { Red: true } r)
      return new Tree(true, new Tree(false, n.Left, n.Key, n.Val, r.Left), r.Key, r.Val, new Tree(false, r.Right, kv, vv, t));
    return new Tree(false, new Tree(true, n.Left, n.Key, n.Val, n.Right), kv, vv, t);
  }

  static Tree Balance2(Tree t, long kv, bool vv, Tree n) {
    if (n == null) return null;
    if (n.Left is { Red: true } l)
      return new Tree(true, new Tree(false, t, kv, vv, l.Left), l.Key, l.Val, new Tree(false, l.Right, n.Key, n.Val, n.Right));
    if (n.Right is { Red: true } r)
      return new Tree(true, new Tree(false, t, kv, vv, n.Left), n.Key, n.Val, new Tree(false, r.Left, r.Key, r.Val, r.Right));
    return new Tree(false, t, kv, vv, new Tree(true, n.Left, n.Key, n.Val, n.Right));
  }

  static Tree Ins(Tree t, long kx, bool vx) {
    if (t == null) return new Tree(true, null, kx, vx, null);
    if (t.Red) {
      if (kx < t.Key) return new Tree(true, Ins(t.Left, kx, vx), t.Key, t.Val, t.Right);
      if (t.Key < kx) return new Tree(true, t.Left, t.Key, t.Val, Ins(t.Right, kx, vx));
      return new Tree(true, t.Left, kx, vx, t.Right);
    }
    if (kx < t.Key)
      return IsRed(t.Left) ? Balance1(t.Key, t.Val, t.Right, Ins(t.Left, kx, vx)) : new Tree(false, Ins(t.Left, kx, vx), t.Key, t.Val, t.Right);
    if (t.Key < kx)
      return IsRed(t.Right) ? Balance2(t.Left, t.Key, t.Val, Ins(t.Right, kx, vx)) : new Tree(false, t.Left, t.Key, t.Val, Ins(t.Right, kx, vx));
    return new Tree(false, t.Left, kx, vx, t.Right);
  }

  static Tree SetBlack(Tree t) => t == null ? null : new Tree(false, t.Left, t.Key, t.Val, t.Right);

  static Tree Insert(Tree t, long k, bool v) => IsRed(t) ? SetBlack(Ins(t, k, v)) : Ins(t, k, v);

  static long Fold(Func<long, bool, long, long> f, Tree t, long b) => t == null ? b : Fold(f, t.Right, f(t.Key, t.Val, Fold(f, t.Left, b)));

  static void Main(string[] args) {
    long n = args.Length > 0 ? long.Parse(args[0]) : 4200000;
    Tree m = null;
    while (n > 0) { n--; m = Insert(m, n, n % 10 == 0); }
    Console.WriteLine(Fold((_, v, r) => v ? r + 1 : r, m, 0));
  }
}
