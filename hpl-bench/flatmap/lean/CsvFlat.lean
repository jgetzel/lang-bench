import Std.Data.HashMap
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
structure Rng where
  s : UInt64

def Rng.next (r : Rng) : Rng × Nat :=
  let s := r.s * 6364136223846793005 + 1442695040888963407
  (⟨s⟩, (s >>> 33).toNat)

structure Row where
  region : String
  product : String
  qty : Nat
  cents : Nat
deriving Repr, Inhabited

structure Agg where
  count : Nat := 0
  qty : Nat := 0
  cents : Nat := 0
deriving Repr, Inhabited

def regions : Array String := #["north", "south", "east", "west", "central", "overseas"]
def products : Array String := #["widget", "gadget", "gizmo", "doohickey", "thingamajig", "whatsit", "sprocket", "flange"]

def genCsv (rows : Nat) (seed : UInt64) : String := Id.run do
  let mut r : Rng := ⟨seed⟩
  let mut out := "region,product,qty,price\n"
  for _ in [0:rows] do
    let (r1, a) := r.next
    let (r2, b) := r1.next
    let (r3, c) := r2.next
    r := r3
    let price := c % 100000
    out := out ++ regions[a % regions.size]! ++ "," ++ products[b % products.size]! ++ "," ++ toString (b % 20 + 1) ++ "," ++
      toString (price / 100) ++ "." ++ (if price % 100 < 10 then "0" else "") ++ toString (price % 100) ++ "\n"
  return out

def parseCents (s : String) : Option Nat :=
  match s.splitOn "." with
  | [d] => d.toNat?.map (· * 100)
  | [d, c] => do
    let d ← d.toNat?
    let c' ← c.toNat?
    if c.length != 2 then none else some (d * 100 + c')
  | _ => none

def parseRow (line : String) : Except String Row :=
  match line.splitOn "," with
  | [rg, pr, q, p] =>
    match q.toNat?, parseCents p with
    | some q, some c => .ok { region := rg, product := pr, qty := q, cents := c }
    | _, _ => .error s!"bad number in: {line}"
  | fs => .error s!"expected 4 fields, got {fs.length}: {line}"

def parseCsv (txt : String) : Except String (Array Row) := do
  let lines := txt.splitOn "\n"
  let mut rows := #[]
  for line in lines.drop 1 do
    if line.isEmpty then continue
    rows := rows.push (← parseRow line)
  return rows

def aggregate (rows : Array Row) : FlatMap String Agg := Id.run do
  let mut m : FlatMap String Agg := FlatMap.empty
  for r in rows do
    let k := r.region ++ "/" ++ r.product
    let a := m.getD k {}
    m := m.insert k { count := a.count + 1, qty := a.qty + r.qty, cents := a.cents + r.qty * r.cents }
  return m

def fmtMoney (c : Nat) : String :=
  s!"{c / 100}.{if c % 100 < 10 then "0" else ""}{c % 100}"

def report (m : FlatMap String Agg) : Array String :=
  let items := m.toArray.qsort fun a b => a.1 < b.1
  items.map fun (k, a) => s!"{k} n={a.count} qty={a.qty} total={fmtMoney a.cents}"

def hashStr (h : UInt64) (s : String) : UInt64 :=
  s.foldl (fun h c => (h ^^^ c.toNat.toUInt64) * 1099511628211) h

def main (args : List String) : IO UInt32 := do
  let n := (args.head?.bind String.toNat?).getD 100000
  let t0 ← IO.monoNanosNow
  let txt := genCsv n 99
  match parseCsv txt with
  | .error e => IO.eprintln e; return 1
  | .ok rows =>
    let m := aggregate rows
    let lines := report m
    let mut h : UInt64 := 1469598103934665603
    for l in lines do h := hashStr h l
    let byRegion := rows.foldl (init := (FlatMap.empty : FlatMap String Nat)) fun acc r =>
      acc.insert r.region (acc.getD r.region 0 + r.qty * r.cents)
    for (k, v) in byRegion.toArray.qsort (fun a b => a.1 < b.1) do h := hashStr h s!"{k}:{v}"
    let t1 ← IO.monoNanosNow
    IO.println s!"{h} {rows.size} {lines.size} {t1 - t0}"
    return 0
