import Std.Data.HashMap
/-! Vendored copies of Init functions (Lean v4.35.0 source: Init/Data/String/Slice.lean, Init/Data/String/Legacy.lean,
Init/Data/String/Defs.lean, Init/Data/Repr.lean), renamed into `V`, so hpl compiles them from source instead of calling the
toolchain's `l_*` code. Bench only (research/29-t12). Bodies are the library's, unchanged. -/
namespace V

def isNat (s : String.Slice) : Bool := Id.run do
  let mut lastWasDigit := false
  for c in s do
    if c = '_' then
      if !lastWasDigit then
        return false
      lastWasDigit := false
    else if c.isDigit then
      lastWasDigit := true
    else
      return false
  return lastWasDigit

def sliceToNat? (s : String.Slice) : Option Nat :=
  if isNat s then
    some <| s.foldl (fun n c => if c = '_' then n else n * 10 + (c.toNat - '0'.toNat)) 0
  else
    none

def toNat? (s : String) : Option Nat := sliceToNat? s.toSlice

-- partial: Init's termination proof uses lemmas private to Init; the body is unchanged
partial def splitOnAux (s sep : String) (b : String.Pos.Raw) (i : String.Pos.Raw) (j : String.Pos.Raw) (r : List String) : List String :=
  if i.atEnd s then
    let r := (b.extract s i)::r
    r.reverse
  else
    if i.get s == j.get sep then
      let i := i.next s
      let j := j.next sep
      if j.atEnd sep then
        splitOnAux s sep i i 0 (b.extract s (i.unoffsetBy j)::r)
      else
        splitOnAux s sep b i j r
    else
      splitOnAux s sep b ((i.unoffsetBy j).next s) 0 r

@[inline] def splitOn (s : String) (sep : String := " ") : List String :=
  if sep == "" then [s] else splitOnAux s sep 0 0 0 []

def intercalate (s : String) : List String → String
  | []      => ""
  | a :: as => go a s as
where go (acc : String) (s : String) : List String → String
  | a :: as => go (acc ++ s ++ a) s as
  | []      => acc

def digitChar (n : Nat) : Char :=
  if n = 0 then '0' else if n = 1 then '1' else if n = 2 then '2' else if n = 3 then '3' else
  if n = 4 then '4' else if n = 5 then '5' else if n = 6 then '6' else if n = 7 then '7' else
  if n = 8 then '8' else if n = 9 then '9' else '*'

def toDigitsCore (base : Nat) : Nat → Nat → List Char → List Char
  | 0,      _, ds => ds
  | fuel+1, n, ds =>
    let d  := digitChar <| n % base;
    let n' := n / base;
    if n' = 0 then d::ds
    else toDigitsCore base fuel n' (d::ds)

def toDigits (base : Nat) (n : Nat) : List Char := toDigitsCore base (n+1) n []

private def reprArray : Array String := Id.run do
  List.range 128 |>.map (·.toUSize.repr) |> Array.mk

def natRepr (n : Nat) : String :=
  if h : n < reprArray.size then reprArray[n] else
  if h : n < USize.size then (USize.ofNatLT n h).repr
  else String.ofList (toDigits 10 n)

def intRepr : Int → String
  | .ofNat m   => natRepr m
  | .negSucc m => "-" ++ natRepr (Nat.succ m)

end V
/-! CSV aggregation pipeline: generate text, split into records and fields, parse, group by key in a HashMap, sort, report.
Ordinary Lean; not tuned for any backend. -/
open Std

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
deriving Repr

structure Agg where
  count : Nat := 0
  qty : Nat := 0
  cents : Nat := 0
deriving Repr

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
    out := out ++ regions[a % regions.size]! ++ "," ++ products[b % products.size]! ++ "," ++ V.natRepr (b % 20 + 1) ++ "," ++
      V.natRepr (price / 100) ++ "." ++ (if price % 100 < 10 then "0" else "") ++ V.natRepr (price % 100) ++ "\n"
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

def aggregate (rows : Array Row) : HashMap String Agg := Id.run do
  let mut m : HashMap String Agg := {}
  for r in rows do
    let k := r.region ++ "/" ++ r.product
    let a := m.getD k {}
    m := m.insert k { count := a.count + 1, qty := a.qty + r.qty, cents := a.cents + r.qty * r.cents }
  return m

def fmtMoney (c : Nat) : String :=
  s!"{c / 100}.{if c % 100 < 10 then "0" else ""}{c % 100}"

def report (m : HashMap String Agg) : Array String :=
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
    let byRegion := rows.foldl (init := ({} : HashMap String Nat)) fun acc r =>
      acc.insert r.region (acc.getD r.region 0 + r.qty * r.cents)
    for (k, v) in byRegion.toList.toArray.qsort (fun a b => a.1 < b.1) do h := hashStr h s!"{k}:{v}"
    let t1 ← IO.monoNanosNow
    IO.println s!"{h} {rows.size} {lines.size} {t1 - t0}"
    return 0
