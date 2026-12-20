import Batteries.Data.BinaryHeap.Basic
import Batteries.Recycling.RBTree.Basic
/-! Batteries.Data.BinaryHeap and Batteries.Data.RBMap on n random keys. Output matches rust/src/bin/bat.rs (BinaryHeap, BTreeMap). -/
open Batteries RBTree

def lcg (x : UInt64) : UInt64 := x * 6364136223846793005 + 1442695040888963407

def main (args : List String) : IO UInt32 := do
  let n := (args.head? >>= String.toNat?).getD 200000
  -- heap: push n keys, pop all, order-sensitive checksum; also top-8 after interleaved insert/pop
  let mut r : UInt64 := 7
  let mut h : BinaryHeap Nat := BinaryHeap.empty
  for _ in [0:n] do
    r := lcg r
    h := h.insert (r >>> 24).toNat
  let mut acc : UInt64 := 0
  let mut popped := 0
  while h.size > 0 do
    match h.max with
    | some x => acc := (acc ^^^ x.toUInt64) * 1099511628211; popped := popped + 1
    | none => pure ()
    h := h.popMax
    if popped % 3 == 0 && popped < n then
      r := lcg r
      h := h.insert (r >>> 24).toNat
  -- map: insert n keys, look up 2n keys, erase every other inserted key, fold
  let mut m : RBMap Nat Nat compare := {}
  r := 99
  for i in [0:n] do
    r := lcg r
    m := m.insert ((r >>> 30).toNat % (4 * n)) i
  let mut hits := 0
  let mut vsum := 0
  for _ in [0:2*n] do
    r := lcg r
    match m.find? ((r >>> 30).toNat % (4 * n)) with
    | some v => hits := hits + 1; vsum := vsum + v
    | none => pure ()
  let size0 := m.size
  r := 99
  for i in [0:n] do
    r := lcg r
    if i % 2 == 0 then m := m.erase ((r >>> 30).toNat % (4 * n))
  let (cnt, ksum) := RBMap.foldl (fun (c, s) k v => (c + 1, s + k * (v % 7))) (0, 0) m
  IO.println s!"n={n} heap={acc} popped={popped} map0={size0} hits={hits} vsum={vsum} map1={m.size} fold={cnt},{ksum}"
  return 0
