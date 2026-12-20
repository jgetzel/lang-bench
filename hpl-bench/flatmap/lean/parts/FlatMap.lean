structure FlatMap (K V : Type) where
  keys : Array K
  vals : Array V
  tags : ByteArray
  size : Nat
  used : Nat

namespace FlatMap
variable {K V : Type} [BEq K] [Hashable K] [Inhabited K] [Inhabited V]

def zeros (cap : Nat) : ByteArray := Id.run do
  let mut t := ByteArray.emptyWithCapacity cap
  for _ in [0:cap] do t := t.push 0
  return t

def empty (cap : Nat := 8) : FlatMap K V :=
  { keys := Array.replicate cap default, vals := Array.replicate cap default, tags := zeros cap, size := 0, used := 0 }

@[inline] def slot (m : FlatMap K V) (k : K) : Nat :=
  (((hash k) * 0x9E3779B97F4A7C15) >>> 32).toNat &&& (m.keys.size - 1)

@[specialize] def find (m : FlatMap K V) (k : K) : Nat :=
  let mask := m.keys.size - 1
  let rec go (i : Nat) (fuel : Nat) : Nat :=
    match fuel with
    | 0 => m.keys.size
    | fuel + 1 =>
      let t := m.tags.get! i
      if t == 0 then m.keys.size
      else if t == 1 && m.keys[i]! == k then i
      else go ((i + 1) &&& mask) fuel
  go (m.slot k) m.keys.size

@[inline] def getD (m : FlatMap K V) (k : K) (d : V) : V :=
  let i := m.find k
  if i == m.keys.size then d else m.vals[i]!

@[specialize] def put (m : FlatMap K V) (k : K) (v : V) : FlatMap K V :=
  let mask := m.keys.size - 1
  let rec go (i : Nat) (fuel : Nat) : Nat :=
    match fuel with
    | 0 => i
    | fuel + 1 => if m.tags.get! i == 1 then go ((i + 1) &&& mask) fuel else i
  let i := go (m.slot k) m.keys.size
  let reused := m.tags.get! i == 2
  { m with keys := m.keys.set! i k, vals := m.vals.set! i v, tags := m.tags.set! i 1,
           size := m.size + 1, used := if reused then m.used else m.used + 1 }

@[specialize] def grow (m : FlatMap K V) : FlatMap K V := Id.run do
  let cap := if m.size * 4 >= m.keys.size then m.keys.size * 2 else m.keys.size
  let mut n : FlatMap K V := empty cap
  for i in [0:m.keys.size] do
    if m.tags.get! i == 1 then n := n.put m.keys[i]! m.vals[i]!
  return n

@[specialize] def insert (m : FlatMap K V) (k : K) (v : V) : FlatMap K V :=
  let i := m.find k
  if i != m.keys.size then { m with vals := m.vals.set! i v }
  else
    let m := if (m.used + 1) * 2 > m.keys.size then m.grow else m
    m.put k v

@[specialize] def erase (m : FlatMap K V) (k : K) : FlatMap K V :=
  let i := m.find k
  if i == m.keys.size then m else { m with tags := m.tags.set! i 2, size := m.size - 1 }

@[specialize] def fold {A : Type} (m : FlatMap K V) (f : A → K → V → A) (init : A) : A := Id.run do
  let mut a := init
  for i in [0:m.keys.size] do
    if m.tags.get! i == 1 then a := f a m.keys[i]! m.vals[i]!
  return a

def toArray (m : FlatMap K V) : Array (K × V) := m.fold (fun a k v => a.push (k, v)) #[]
end FlatMap
