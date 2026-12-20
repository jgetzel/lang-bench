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
/-! A JSON value type, parser, printer and pretty-printer, written the way a Lean user would:
String/Substring, Except, structural inductive types, List and Array combinators. Not tuned for any backend. -/

inductive Json where
  | null
  | bool (b : Bool)
  | num (n : Int)
  | str (s : String)
  | arr (xs : Array Json)
  | obj (kvs : List (String × Json))
deriving Inhabited

namespace Json

partial def beq : Json → Json → Bool
  | null, null => true
  | bool a, bool b => a == b
  | num a, num b => a == b
  | str a, str b => a == b
  | arr a, arr b => a.size == b.size && (a.zip b).all fun (x, y) => beq x y
  | obj a, obj b => a.length == b.length && (a.zip b).all fun ((k, x), (l, y)) => k == l && beq x y
  | _, _ => false

instance : BEq Json := ⟨beq⟩

/-! ### Printing -/

def escapeChar (c : Char) : String :=
  match c with
  | '"' => "\\\""
  | '\\' => "\\\\"
  | '\n' => "\\n"
  | '\t' => "\\t"
  | '\r' => "\\r"
  | c => if c.toNat < 32 then "\\u00" ++ (String.singleton (Nat.digitChar (c.toNat / 16))) ++ String.singleton (Nat.digitChar (c.toNat % 16))
         else String.singleton c

def escape (s : String) : String :=
  s.foldl (fun acc c => acc ++ escapeChar c) ""

partial def compress : Json → String
  | null => "null"
  | bool true => "true"
  | bool false => "false"
  | num n => V.intRepr n
  | str s => "\"" ++ escape s ++ "\""
  | arr xs => "[" ++ V.intercalate "," (xs.toList.map compress) ++ "]"
  | obj kvs => "{" ++ V.intercalate "," (kvs.map fun (k, v) => "\"" ++ escape k ++ "\":" ++ compress v) ++ "}"

def indentStr (n : Nat) : String := "".pushn ' ' (2 * n)

partial def pretty (j : Json) (depth : Nat := 0) : String :=
  match j with
  | arr xs =>
    if xs.isEmpty then "[]"
    else
      let items := xs.toList.map fun x => indentStr (depth + 1) ++ pretty x (depth + 1)
      "[\n" ++ V.intercalate ",\n" items ++ "\n" ++ indentStr depth ++ "]"
  | obj kvs =>
    if kvs.isEmpty then "{}"
    else
      let items := kvs.map fun (k, v) => indentStr (depth + 1) ++ "\"" ++ escape k ++ "\": " ++ pretty v (depth + 1)
      "{\n" ++ V.intercalate ",\n" items ++ "\n" ++ indentStr depth ++ "}"
  | j => compress j

/-! ### Parsing -/

structure Parser where
  input : String
  pos : String.Pos.Raw

abbrev P := StateT Parser (Except String)

def peek? : P (Option Char) := do
  let s ← get
  if s.pos.atEnd s.input then return none else return some (s.pos.get s.input)

def advance : P Unit :=
  modify fun s => { s with pos := s.pos.next s.input }

def fail {α} (msg : String) : P α := do
  let s ← get
  throw s!"{msg} at offset {s.pos.byteIdx}"

partial def skipWs : P Unit := do
  match ← peek? with
  | some c => if c == ' ' || c == '\n' || c == '\t' || c == '\r' then advance; skipWs
  | none => pure ()

def expect (c : Char) : P Unit := do
  match ← peek? with
  | some d => if c == d then advance else fail s!"expected '{c}', found '{d}'"
  | none => fail s!"expected '{c}', found end of input"

def keyword (kw : String) (v : Json) : P Json := do
  for c in kw.toList do expect c
  return v

def hexVal (c : Char) : Option Nat :=
  if '0' ≤ c && c ≤ '9' then some (c.toNat - '0'.toNat)
  else if 'a' ≤ c && c ≤ 'f' then some (c.toNat - 'a'.toNat + 10)
  else if 'A' ≤ c && c ≤ 'F' then some (c.toNat - 'A'.toNat + 10)
  else none

def parseHex4 : P Nat := do
  let mut v := 0
  for _ in [0:4] do
    match ← peek? with
    | some c =>
      match hexVal c with
      | some d => v := v * 16 + d; advance
      | none => fail "bad hex digit"
    | none => fail "unterminated escape"
  return v

partial def parseStrBody (acc : String) : P String := do
  match ← peek? with
  | none => fail "unterminated string"
  | some '"' => advance; return acc
  | some '\\' =>
    advance
    match ← peek? with
    | some 'n' => advance; parseStrBody (acc.push '\n')
    | some 't' => advance; parseStrBody (acc.push '\t')
    | some 'r' => advance; parseStrBody (acc.push '\r')
    | some '"' => advance; parseStrBody (acc.push '"')
    | some '\\' => advance; parseStrBody (acc.push '\\')
    | some '/' => advance; parseStrBody (acc.push '/')
    | some 'u' =>
      advance
      let v ← parseHex4
      parseStrBody (acc.push (Char.ofNat v))
    | _ => fail "bad escape"
  | some c => advance; parseStrBody (acc.push c)

def parseString : P String := do
  expect '"'
  parseStrBody ""

partial def parseDigits (acc : Nat) (n : Nat) : P (Nat × Nat) := do
  match ← peek? with
  | some c =>
    if c.isDigit then advance; parseDigits (acc * 10 + (c.toNat - '0'.toNat)) (n + 1)
    else return (acc, n)
  | none => return (acc, n)

def parseNumber : P Json := do
  let neg ← do
    match ← peek? with
    | some '-' => advance; pure true
    | _ => pure false
  let (v, n) ← parseDigits 0 0
  if n == 0 then fail "expected digits"
  return .num (if neg then -(v : Int) else v)

mutual
  partial def parseValue : P Json := do
    skipWs
    match ← peek? with
    | none => fail "unexpected end of input"
    | some 'n' => keyword "null" .null
    | some 't' => keyword "true" (.bool true)
    | some 'f' => keyword "false" (.bool false)
    | some '"' => return .str (← parseString)
    | some '[' => advance; parseArray #[]
    | some '{' => advance; parseObject []
    | some c => if c == '-' || c.isDigit then parseNumber else fail s!"unexpected '{c}'"

  partial def parseArray (acc : Array Json) : P Json := do
    skipWs
    match ← peek? with
    | some ']' => advance; return .arr acc
    | _ =>
      let v ← parseValue
      skipWs
      match ← peek? with
      | some ',' => advance; parseArray (acc.push v)
      | some ']' => advance; return .arr (acc.push v)
      | _ => fail "expected ',' or ']'"

  partial def parseObject (acc : List (String × Json)) : P Json := do
    skipWs
    match ← peek? with
    | some '}' => advance; return .obj acc.reverse
    | _ =>
      skipWs
      let k ← parseString
      skipWs
      expect ':'
      let v ← parseValue
      skipWs
      match ← peek? with
      | some ',' => advance; parseObject ((k, v) :: acc)
      | some '}' => advance; return .obj (((k, v) :: acc).reverse)
      | _ => fail "expected ',' or '}'"
end

def parse (s : String) : Except String Json :=
  match (do let v ← parseValue; skipWs; if (← peek?).isSome then fail "trailing input" else pure v : P Json).run ⟨s, 0⟩ with
  | .ok (v, _) => .ok v
  | .error e => .error e

/-! ### Queries -/

def get? (j : Json) (k : String) : Option Json :=
  match j with
  | obj kvs => kvs.lookup k
  | _ => none

partial def depth : Json → Nat
  | arr xs => 1 + xs.foldl (fun m x => max m (depth x)) 0
  | obj kvs => 1 + kvs.foldl (fun m (_, x) => max m (depth x)) 0
  | _ => 0

partial def count : Json → Nat
  | arr xs => 1 + xs.foldl (fun n x => n + count x) 0
  | obj kvs => 1 + kvs.foldl (fun n (_, x) => n + count x) 0
  | _ => 1

partial def sumNums : Json → Int
  | num n => n
  | arr xs => xs.foldl (fun n x => n + sumNums x) 0
  | obj kvs => kvs.foldl (fun n (_, x) => n + sumNums x) 0
  | _ => 0

partial def sortKeys : Json → Json
  | arr xs => arr (xs.map sortKeys)
  | obj kvs =>
    let sorted := (kvs.map fun (k, v) => (k, sortKeys v)).toArray.qsort (fun a b => a.1 < b.1)
    obj sorted.toList
  | j => j

end Json

/-! ### Deterministic input -/

structure Rng where
  s : UInt64

def Rng.next (r : Rng) : Rng × Nat :=
  let s := r.s * 6364136223846793005 + 1442695040888963407
  (⟨s⟩, (s >>> 33).toNat)

def names : Array String :=
  #["id", "name", "tags", "pos", "meta", "items", "value", "kind", "note", "ok"]

partial def genJson (r : Rng) (fuel : Nat) : Rng × Json :=
  let (r, k) := r.next
  match (if fuel == 0 then k % 4 else k % 7) with
  | 0 => (r, .null)
  | 1 => (r, .bool (k / 7 % 2 == 0))
  | 2 => let (r, n) := r.next; (r, .num ((n % 200000 : Nat) - (100000 : Int)))
  | 3 => let (r, n) := r.next; (r, .str s!"s{n % 1000}\t\"q\"\n")
  | 4 | 5 =>
    let (r, n) := r.next
    let len := n % 5
    let (r, xs) := (List.range len).foldl (fun (r, xs) _ => let (r, x) := genJson r (fuel - 1); (r, xs.push x)) (r, #[])
    (r, .arr xs)
  | _ =>
    let (r, n) := r.next
    let len := n % 5
    let (r, kvs) := (List.range len).foldl (fun (r, kvs) i =>
      let (r, x) := genJson r (fuel - 1)
      (r, (names[(i * 3 + n) % names.size]! ++ V.natRepr i, x) :: kvs)) (r, [])
    (r, .obj kvs.reverse)

def fnv (s : String) (h : UInt64) : UInt64 :=
  s.foldl (fun h c => (h ^^^ c.toNat.toUInt64) * 1099511628211) h

def main (args : List String) : IO UInt32 := do
  let n := (args.head? >>= String.toNat?).getD 2000
  let mut rng : Rng := ⟨42⟩
  let mut h : UInt64 := 14695981039346656037
  let mut total := 0
  let mut bad := 0
  let mut sample := ""
  for i in [0:n] do
    let (r, doc) := genJson rng 5
    rng := r
    let flat := doc.compress
    let pp := doc.pretty
    match Json.parse flat, Json.parse pp with
    | .ok a, .ok b =>
      if !(a == doc) || !(b == doc) then bad := bad + 1
      if a.sortKeys.compress != b.sortKeys.compress then bad := bad + 1
      total := total + a.count + a.depth
      h := fnv flat h
      h := fnv pp h
      h := h ^^^ (Json.sumNums a).toNat.toUInt64
    | _, _ => bad := bad + 1
    if i == 3 then sample := pp
  match Json.parse "{\"a\": [1, 2 3], \"b\": 1}" with
  | .ok _ => IO.println "unexpected ok"
  | .error e => IO.println s!"error: {e}"
  IO.println sample
  IO.println s!"docs={n} nodes={total} bad={bad} hash={h}"
  return (if bad == 0 then 0 else 1)
