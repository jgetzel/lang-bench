import HexModArith
open Hex

instance : ZMod64.Bounds 998244353 := ⟨by decide, by decide⟩

def loop (n : Nat) (x y z : ZMod64 998244353) : ZMod64 998244353 :=
  match n with
  | 0 => x
  | n + 1 => loop n (x * y + z) (y + 1) z

def main (args : List String) : IO UInt32 := do
  let iters := (args[0]? >>= String.toNat?).getD 100000
  let r := loop iters (ZMod64.ofNat _ 12345) (ZMod64.ofNat _ 67890) (ZMod64.ofNat _ 13)
  IO.println s!"modmul iters={iters} result={r.toNat}"
  return 0
