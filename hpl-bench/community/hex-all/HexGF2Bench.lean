import HexGF2
open Hex

def lcg (s : UInt64) : UInt64 := s * 6364136223846793005 + 1442695040888963407

def randWords (n : Nat) (seed : UInt64) : Array UInt64 := Id.run do
  let mut s := seed
  let mut a := Array.mkEmpty n
  for _ in [0:n] do
    s := lcg s
    a := a.push (s ^^^ (s >>> 29))
  return a

def main (args : List String) : IO UInt32 := do
  let w := (args[0]? >>= String.toNat?).getD 32
  let reps := (args[1]? >>= String.toNat?).getD 4
  let mut acc : UInt64 := 0
  let mut deg : Nat := 0
  for r in [0:reps] do
    let p := GF2Poly.ofWords (randWords w (r.toUInt64 * 2 + 1))
    let q := GF2Poly.ofWords (randWords w (r.toUInt64 * 2 + 2))
    let pq := p * q
    acc := pq.words.foldl (fun a x => (a <<< 1 ||| a >>> 63) ^^^ x) acc
    deg := deg + (pq.degree?.getD 0)
  IO.println s!"gf2 words={w} reps={reps} degsum={deg} checksum={acc}"
  return 0
