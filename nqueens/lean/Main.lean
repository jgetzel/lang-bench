/-! n-queens with lists: all solutions, built row by row as lists that share their tails. Ported from Koka's
test/bench/haskell/nqueens.hs (Koka's bench has no Lean version). `queen + diag ≠ q` is its `queen /= q - diag` on naturals. -/

def safe (queen diag : Nat) : List Nat → Bool
  | [] => true
  | q :: t => queen != q && queen != q + diag && queen + diag != q && safe queen (diag + 1) t

def appendSafe : Nat → List Nat → List (List Nat) → List (List Nat)
  | 0, _, solns => solns
  | k + 1, soln, solns =>
    if safe (k + 1) 1 soln then appendSafe k soln (((k + 1) :: soln) :: solns)
    else appendSafe k soln solns

def extend (n : Nat) (acc : List (List Nat)) : List (List Nat) → List (List Nat)
  | [] => acc
  | soln :: rest => extend n (appendSafe n soln acc) rest

def findSolutions (n : Nat) : Nat → List (List Nat)
  | 0 => [[]]
  | k + 1 => extend n [] (findSolutions n k)

def queens (n : Nat) : Nat := (findSolutions n n).length

def main (args : List String) : IO Unit := do
  let n := (args.head?.bind String.toNat?).getD 13
  IO.println (queens n)
