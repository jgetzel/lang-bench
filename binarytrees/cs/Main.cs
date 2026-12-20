// binary-trees. Transliterated from the Benchmarks Game's plain C program binarytrees.gcc (../c/main.c); the collector frees
// the trees. The Game's C# entries all run the depths on several threads.
using System;

sealed class TreeNode {
  readonly TreeNode left, right;
  TreeNode(TreeNode left, TreeNode right) { this.left = left; this.right = right; }

  public static TreeNode BottomUpTree(int depth) =>
    depth > 0 ? new TreeNode(BottomUpTree(depth - 1), BottomUpTree(depth - 1)) : new TreeNode(null, null);

  public long ItemCheck() => left == null ? 1 : 1 + left.ItemCheck() + right.ItemCheck();
}

static class BinaryTrees {
  static void Main(string[] args) {
    int n = args.Length > 0 ? int.Parse(args[0]) : 10;
    const int minDepth = 4;
    int maxDepth = Math.Max(minDepth + 2, n);
    int stretchDepth = maxDepth + 1;
    Console.WriteLine($"stretch tree of depth {stretchDepth}\t check: {TreeNode.BottomUpTree(stretchDepth).ItemCheck()}");
    var longLivedTree = TreeNode.BottomUpTree(maxDepth);
    for (int depth = minDepth; depth <= maxDepth; depth += 2) {
      long iterations = 1L << (maxDepth - depth + minDepth);
      long check = 0;
      for (long i = 1; i <= iterations; i++) check += TreeNode.BottomUpTree(depth).ItemCheck();
      Console.WriteLine($"{iterations}\t trees of depth {depth}\t check: {check}");
    }
    Console.WriteLine($"long lived tree of depth {maxDepth}\t check: {longLivedTree.ItemCheck()}");
  }
}
