/-! binary-trees. Same work and output as the Benchmarks Game's plain C program binarytrees.gcc (../c/main.c). -/
inductive Tree where
  | nil
  | node (l r : Tree)

/-- `i` only keeps the two recursive calls different: Lean compiles `node (make d) (make d)` to one subtree used twice,
which is not the benchmark's work. Nodes do not store it. -/
def make : Nat → UInt64 → Tree
  | 0, _ => .node .nil .nil
  | d + 1, i => .node (make d (2 * i)) (make d (2 * i + 1))

def check : Tree → Nat
  | .nil => 0
  | .node l r => 1 + check l + check r

def main (args : List String) : IO Unit := do
  let n := (args.head?.bind String.toNat?).getD 10
  let maxDepth := max 6 n
  let stretchDepth := maxDepth + 1
  IO.println s!"stretch tree of depth {stretchDepth}\t check: {check (make stretchDepth 1)}"
  let longLived := make maxDepth 1
  let mut depth := 4
  while depth ≤ maxDepth do
    let iterations := 1 <<< (maxDepth - depth + 4)
    let mut c := 0
    for i in [0:iterations] do
      c := c + check (make depth i.toUInt64)
    IO.println s!"{iterations}\t trees of depth {depth}\t check: {c}"
    depth := depth + 2
  IO.println s!"long lived tree of depth {maxDepth}\t check: {check longLived}"
