/-! fannkuch-redux in functional style: the same permutation order and counters as ../lean/Main.lean, with recursion and
whole-array operations (extract, reverse, append) in place of loops and swaps. -/

/-- The number of prefix reversals until the first element is 0, added to `n`. -/
partial def flips (perm : Array Nat) (n : Nat) : Nat :=
  match perm[0]! with
  | 0 => n
  | k => flips ((perm.extract 0 (k + 1)).reverse ++ perm.extract (k + 1) perm.size) (n + 1)

/-- The first `r + 1` elements rotated left by one. -/
def rotate (perm : Array Nat) (r : Nat) : Array Nat :=
  (perm.extract 1 (r + 1)).push perm[0]! ++ perm.extract (r + 1) perm.size

/-- The permutation after `perm` with its counters, `none` after the last one: rotate the first `r + 1` elements; a counter
that runs out is reset and carries into the next position. -/
partial def next (n : Nat) (perm count : Array Nat) (r : Nat) : Option (Array Nat × Array Nat) :=
  if r == n then none
  else
    let perm := rotate perm r
    match count[r]! with
    | 1 => next n perm (count.set! r (r + 1)) (r + 1)
    | c => some (perm, count.set! r (c - 1))

structure Result where
  checksum : Int
  maxFlips : Nat

partial def search (n : Nat) (perm count : Array Nat) (nperm : Nat) (acc : Result) : Result :=
  let f := flips perm 0
  let acc := ⟨if nperm % 2 == 0 then acc.checksum + f else acc.checksum - f, max acc.maxFlips f⟩
  match next n perm count 1 with
  | none => acc
  | some (perm, count) => search n perm count (nperm + 1) acc

/-- (checksum, maximum flips) over the permutations of `0 .. n-1`. -/
def fannkuch (n : Nat) : Result :=
  search n (Array.range n) ((Array.range n).map (· + 1)) 0 ⟨0, 0⟩

def main (args : List String) : IO Unit := do
  let n := (args.head?.bind String.toNat?).getD 7
  let r := fannkuch n
  IO.println s!"{r.checksum}\nPfannkuchen({n}) = {r.maxFlips}"
