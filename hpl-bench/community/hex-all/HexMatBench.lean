import HexMatrix
open Hex

def lcg (s : UInt64) : UInt64 := s * 6364136223846793005 + 1442695040888963407

def randMat (n : Nat) (seed : UInt64) : Matrix Int n n :=
  Matrix.ofFn fun i j => Int.ofNat ((lcg (lcg (seed + (i.val * n + j.val).toUInt64)) >>> 40).toNat % 2001) - 1000

def main (args : List String) : IO UInt32 := do
  let n := (args[0]? >>= String.toNat?).getD 24
  let reps := (args[1]? >>= String.toNat?).getD 3
  let mut acc : Int := 0
  for r in [0:reps] do
    let a := randMat n (r.toUInt64 * 2 + 1)
    let b := randMat n (r.toUInt64 * 2 + 2)
    let c := a * b
    for i in List.finRange n do
      for j in List.finRange n do
        acc := (acc * 31 + c[(i, j)]) % 1000000007
  IO.println s!"matmul n={n} reps={reps} checksum={acc}"
  return 0
