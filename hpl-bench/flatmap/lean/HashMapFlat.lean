structure FlatU64 where
  keys : Array UInt64
  vals : Array UInt64
  tags : ByteArray
  size : Nat
  used : Nat

namespace FlatU64

def zeros (cap : Nat) : ByteArray := Id.run do
  let mut t := ByteArray.emptyWithCapacity cap
  for _ in [0:cap] do t := t.push 0
  return t

def empty (cap : Nat := 8) : FlatU64 :=
  { keys := Array.replicate cap 0, vals := Array.replicate cap 0, tags := zeros cap, size := 0, used := 0 }

@[inline] def slot (cap : Nat) (k : UInt64) : Nat := (((k * 0x9E3779B97F4A7C15) >>> 32).toUSize &&& (cap.toUSize - 1)).toNat

def find (m : FlatU64) (k : UInt64) : Nat :=
  let cap := m.keys.size
  let rec go (i : Nat) (fuel : Nat) : Nat :=
    match fuel with
    | 0 => cap
    | fuel + 1 =>
      let t := m.tags.get! i
      if t == 0 then cap
      else if t == 1 && m.keys[i]! == k then i
      else go ((i + 1) &&& (cap - 1)) fuel
  go (slot cap k) cap

def getD (m : FlatU64) (k : UInt64) (d : UInt64) : UInt64 :=
  let i := m.find k
  if i == m.keys.size then d else m.vals[i]!

def put (m : FlatU64) (k : UInt64) (v : UInt64) : FlatU64 :=
  let ⟨keys, vals, tags, size, used⟩ := m
  let cap := keys.size
  let rec go (i : Nat) (fuel : Nat) : Nat :=
    match fuel with
    | 0 => i
    | fuel + 1 => if tags.get! i == 1 then go ((i + 1) &&& (cap - 1)) fuel else i
  let i := go (slot cap k) cap
  let reused := tags.get! i == 2
  { keys := keys.set! i k, vals := vals.set! i v, tags := tags.set! i 1, size := size + 1, used := if reused then used else used + 1 }

def grow (m : FlatU64) : FlatU64 := Id.run do
  let cap := if m.size * 4 >= m.keys.size then m.keys.size * 2 else m.keys.size
  let mut n := empty cap
  for i in [0:m.keys.size] do
    if m.tags.get! i == 1 then n := n.put m.keys[i]! m.vals[i]!
  return n

def insert (m : FlatU64) (k : UInt64) (v : UInt64) : FlatU64 :=
  let i := m.find k
  if i != m.keys.size then { m with vals := m.vals.set! i v }
  else
    let m := if (m.used + 1) * 2 > m.keys.size then m.grow else m
    m.put k v

def erase (m : FlatU64) (k : UInt64) : FlatU64 :=
  let i := m.find k
  if i == m.keys.size then m else { m with tags := m.tags.set! i 2, size := m.size - 1 }

def fold {A : Type} (m : FlatU64) (f : A → UInt64 → UInt64 → A) (init : A) : A := Id.run do
  let mut a := init
  for i in [0:m.keys.size] do
    if m.tags.get! i == 1 then a := f a m.keys[i]! m.vals[i]!
  return a
end FlatU64
def main (args : List String) : IO UInt32 := do
  let n := (args.head?.bind String.toNat?).getD 10000000
  let t0 ← IO.monoNanosNow
  let mut m : FlatU64 := FlatU64.empty
  let mut s : UInt64 := n.toUInt64 + 1
  for i in [0:n] do
    s := s * 6364136223846793005 + 1442695040888963407
    let k := (s >>> 40) &&& 0xFFFFF
    m := m.insert k (m.getD k 0 + i.toUInt64)
    if i % 4 == 3 then
      m := m.erase k
  let sum := m.fold (fun a k v => a + k * 31 + v) 0
  let t1 ← IO.monoNanosNow
  IO.println s!"{sum * 1000003 + m.size.toUInt64} {t1 - t0}"
  return 0
