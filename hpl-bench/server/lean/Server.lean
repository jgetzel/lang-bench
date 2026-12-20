import Std.Data.HashMap
open Std (HashMap)

inductive J where
  | null
  | bool (b : Bool)
  | num (n : Nat)
  | str (s : String)
  | arr (a : Array J)
  | obj (kv : Array (String × J))
  deriving Inhabited

def J.field : J → String → J
  | .obj kv, k => match kv.find? (·.1 == k) with
    | some (_, v) => v
    | none => .null
  | _, _ => .null

def J.asNat : J → Nat
  | .num n => n
  | _ => 0

def J.asStr : J → String
  | .str s => s
  | _ => ""

def J.asArr : J → Array J
  | .arr a => a
  | _ => #[]

partial def parseStr (b : ByteArray) (i : Nat) (acc : String) : String × Nat :=
  let c := b[i]!
  if c == 34 then (acc, i + 1) else parseStr b (i + 1) (acc.push (Char.ofNat c.toNat))

partial def parseNum (b : ByteArray) (i : Nat) (acc : Nat) : Nat × Nat :=
  let c := b[i]!
  if 48 ≤ c && c ≤ 57 then parseNum b (i + 1) (acc * 10 + (c - 48).toNat) else (acc, i)

mutual
partial def parseVal (b : ByteArray) (i : Nat) : J × Nat :=
  match b[i]! with
  | 34 => let (s, j) := parseStr b (i + 1) ""; (.str s, j)
  | 91 => parseArr b (i + 1) #[]
  | 123 => parseObj b (i + 1) #[]
  | 116 => (.bool true, i + 4)
  | 102 => (.bool false, i + 5)
  | 110 => (.null, i + 4)
  | _ => let (n, j) := parseNum b i 0; (.num n, j)

partial def parseArr (b : ByteArray) (i : Nat) (acc : Array J) : J × Nat :=
  if b[i]! == 93 then (.arr acc, i + 1)
  else
    let (v, j) := parseVal b i
    if b[j]! == 44 then parseArr b (j + 1) (acc.push v) else (.arr (acc.push v), j + 1)

partial def parseObj (b : ByteArray) (i : Nat) (acc : Array (String × J)) : J × Nat :=
  if b[i]! == 125 then (.obj acc, i + 1)
  else
    let (k, j) := parseStr b (i + 1) ""
    let (v, j) := parseVal b (j + 1)
    if b[j]! == 44 then parseObj b (j + 1) (acc.push (k, v)) else (.obj (acc.push (k, v)), j + 1)
end

@[noinline] def parse (text : String) : J := (parseVal text.toUTF8 0).1

structure User where
  name : String
  tier : Nat
  credit : Nat

structure World where
  users : HashMap String User
  prices : HashMap String Nat
  coupons : HashMap String Nat
  tiers : Array String
  tierPct : Array Nat

def mkWorld : World := Id.run do
  let mut users := {}
  for i in [0:1000] do
    users := users.insert s!"u{i}" { name := s!"u{i}", tier := i % 4, credit := 2000 + i * 7919 % 60000 }
  let mut prices := {}
  for k in [0:2000] do
    prices := prices.insert s!"s{k}" (100 + k * 37 % 900)
  let mut coupons := {}
  for c in [0:20] do
    coupons := coupons.insert s!"c{c}" (1 + c * 7 % 12)
  return { users, prices, coupons, tiers := #["basic", "silver", "gold", "platinum"], tierPct := #[0, 5, 10, 15] }

@[noinline] def handle (w : World) (req : J) : J :=
  let id := req.field "id"
  match w.users[(req.field "user").asStr]? with
  | none => .obj #[("id", id), ("error", .str "no_user")]
  | some u =>
    let coupon := match req.field "coupon" with
      | .str c => w.coupons.getD c 0
      | _ => 0
    let pct := w.tierPct[u.tier]! + coupon
    let (lines, unknown, subtotal) := (req.field "items").asArr.foldl (init := (#[], #[], 0)) fun (ls, us, sub) item =>
      let sku := (item.field "sku").asStr
      let qty := (item.field "qty").asNat
      match w.prices[sku]? with
      | some p => (ls.push (.obj #[("sku", .str sku), ("qty", .num qty), ("unit", .num p), ("total", .num (p * qty))]), us, sub + p * qty)
      | none => (ls, us.push (.str sku), sub)
    let discount := subtotal * pct / 100
    let total := subtotal - discount
    let status := if total ≤ u.credit then "ok" else "over_credit"
    .obj #[("id", id), ("user", .str u.name), ("tier", .str w.tiers[u.tier]!), ("lines", .arr lines),
      ("subtotal", .num subtotal), ("discount", .num discount), ("total", .num total), ("status", .str status),
      ("tags", .arr ((req.field "tags").asArr.map fun t => .str ("x:" ++ t.asStr))), ("unknown", .arr unknown)]

partial def render (j : J) (out : String) : String :=
  match j with
  | .null => out ++ "null"
  | .bool b => out ++ (if b then "true" else "false")
  | .num n => out ++ toString n
  | .str s => (out.push '"' ++ s).push '"'
  | .arr a => Id.run do
    let mut o := out.push '['
    for i in [0:a.size] do
      if i > 0 then o := o.push ','
      o := render a[i]! o
    return o.push ']'
  | .obj kv => Id.run do
    let mut o := out.push '{'
    for i in [0:kv.size] do
      if i > 0 then o := o.push ','
      o := render kv[i]!.2 ((o.push '"' ++ kv[i]!.1).push '"' |>.push ':')
    return o.push '}'

@[noinline] def renderTop (j : J) : String := render j ""

def step (s : UInt64) : UInt64 := s * 6364136223846793005 + 1442695040888963407
def below (s : UInt64) (n : UInt64) : Nat := ((s >>> 33) % n).toNat

def genReq (i : Nat) (s : UInt64) : String × UInt64 := Id.run do
  let mut s := step s
  let mut out := s!"\{\"id\":{i},\"user\":\"u{below s 1100}\",\"items\":["
  s := step s
  let k := 1 + below s 6
  for j in [0:k] do
    s := step s
    let sku := below s 2100
    s := step s
    let q := 1 + below s 5
    out := out ++ (if j == 0 then "" else ",") ++ s!"\{\"sku\":\"s{sku}\",\"qty\":{q}}"
  out := out ++ "],\"tags\":["
  s := step s
  let t := below s 4
  for j in [0:t] do
    s := step s
    out := out ++ (if j == 0 then "" else ",") ++ s!"\"t{below s 50}\""
  s := step s
  let c := below s 4
  s := step s
  out := out ++ "],\"coupon\":" ++ (if c == 0 then s!"\"c{below s 20}\"" else "null") ++ "}"
  return (out, s)

def fnv (h : UInt64) (s : String) : UInt64 :=
  s.foldl (fun h c => (h ^^^ c.toNat.toUInt64) * 1099511628211) h

def main (args : List String) : IO Unit := do
  let n := (args.head? >>= String.toNat?).getD 100000
  let w := mkWorld
  let reqs := Id.run do
    let mut s : UInt64 := 7
    let mut rs := Array.mkEmpty n
    for i in [0:n] do
      let (r, s') := genReq i s
      s := s'
      rs := rs.push r
    return rs
  let mut acc : UInt64 := 14695981039346656037
  let mut bytesIn := 0
  let mut bytesOut := 0
  for text in reqs do
    let req := parse text
    let resp := handle w req
    let out := renderTop resp
    bytesIn := bytesIn + text.utf8ByteSize
    bytesOut := bytesOut + out.utf8ByteSize
    acc := fnv acc out
  IO.println s!"requests={n} in={bytesIn} out={bytesOut} checksum={acc}"
