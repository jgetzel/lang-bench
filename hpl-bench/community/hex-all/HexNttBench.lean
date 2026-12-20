import HexModArith
open Hex

def lcg (s : UInt64) : UInt64 := s * 6364136223846793005 + 1442695040888963407

def randArr (n : Nat) (seed : UInt64) (m : Nat) : Array Int := Id.run do
  let mut s := seed
  let mut a := Array.mkEmpty n
  for _ in [0:n] do
    s := lcg s
    a := a.push (Int.ofNat ((s >>> 33).toNat % m))
  return a

def main (args : List String) : IO UInt32 := do
  let logn := (args[0]? >>= String.toNat?).getD 12
  let reps := (args[1]? >>= String.toNat?).getD 3
  let n := 2 ^ logn
  let some prime := ZMod64.nttPrimes.find? (·.modulus == 998244353) | return 1
  let mut acc : Int := 0
  for r in [0:reps] do
    let a := randArr (n / 2) (r.toUInt64 * 2 + 1) 1000000
    let b := randArr (n / 2) (r.toUInt64 * 2 + 2) 1000000
    match ZMod64.NttPrime.convolution? prime n a b with
    | none => IO.println "ntt: no plan"; return 2
    | some c => acc := (acc + c.foldl (fun x y => (x * 31 + y) % 1000000007) 0) % 1000000007
  IO.println s!"ntt logn={logn} reps={reps} checksum={acc}"
  return 0
