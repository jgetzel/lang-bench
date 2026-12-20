import HexLLL
open Hex

def lcg (s : UInt64) : UInt64 := s * 6364136223846793005 + 1442695040888963407

def basis (n bits : Nat) : Matrix Int n (n + 1) :=
  Matrix.ofFn fun i j =>
    if j.val = n then Int.ofNat ((lcg (lcg (i.val.toUInt64 + 7)) >>> 11).toNat % 2 ^ bits)
    else if i.val = j.val then 1 else 0

def main (args : List String) : IO UInt32 := do
  let n := max 1 ((args[0]? >>= String.toNat?).getD 8)
  let bits := (args[1]? >>= String.toNat?).getD 20
  if h : 1 ≤ n then
    let r := lllNative (basis n bits) (3 / 4) (by decide +kernel) (by decide +kernel) h
    let mut acc : Int := 0
    for i in List.finRange n do
      for j in List.finRange (n + 1) do
        acc := (acc * 31 + r[(i, j)]) % 1000000007
    let first : Int := if h0 : 0 < n then (List.finRange (n + 1)).foldl (fun s j => s + r[((⟨0, h0⟩ : Fin n), j)] ^ 2) 0 else 0
    IO.println s!"lll n={n} bits={bits} checksum={acc} firstNormSq={first}"
    return 0
  else return 1
