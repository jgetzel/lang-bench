import Std.Data.HashMap
open Std

partial def loop (n i : USize) (s : UInt64) (m : HashMap UInt64 UInt64) : HashMap UInt64 UInt64 :=
  if i < n then
    let s := s * 6364136223846793005 + 1442695040888963407
    let k := (s >>> 40) &&& 0xFFFFF
    let m := m.alter k fun o => some (o.getD 0 + i.toUInt64)
    let m := if i % 4 == 3 then m.erase k else m
    loop n (i + 1) s m
  else m

def main (args : List String) : IO UInt32 := do
  let n := (args.head?.bind String.toNat?).getD 10000000
  let t0 ← IO.monoNanosNow
  let m := loop n.toUSize 0 (n.toUInt64 + 1) {}
  let sum := m.fold (fun sum k v => sum + k * 31 + v) (0 : UInt64)
  let t1 ← IO.monoNanosNow
  IO.println s!"{sum * 1000003 + m.size.toUInt64} {t1 - t0}"
  return 0
