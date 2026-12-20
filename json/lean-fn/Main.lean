/-! JSON parse and query in functional style. The value type and the parser are those of ../lean/Main.lean, which is
already a recursive-descent parser in `StateT Parser (Except String)`; its three loops (keyword, hex digits) are folds here.
The generator threads the random state through `StateM` and joins a list of records; the query maps every record to an
`Option` and folds the sums. -/

inductive Json where
  | null
  | bool (b : Bool)
  | num (n : Int)
  | str (s : String)
  | arr (xs : Array Json)
  | obj (kvs : List (String × Json))
deriving Inhabited

namespace Json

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
  kw.toList.forM expect
  return v

def hexVal (c : Char) : Option Nat :=
  if '0' ≤ c && c ≤ '9' then some (c.toNat - '0'.toNat)
  else if 'a' ≤ c && c ≤ 'f' then some (c.toNat - 'a'.toNat + 10)
  else if 'A' ≤ c && c ≤ 'F' then some (c.toNat - 'A'.toNat + 10)
  else none

def hexDigit : P Nat := do
  match ← peek? with
  | some c =>
    match hexVal c with
    | some d => advance; return d
    | none => fail "bad hex digit"
  | none => fail "unterminated escape"

def parseHex4 : P Nat :=
  (List.range 4).foldlM (fun v _ => (v * 16 + ·) <$> hexDigit) 0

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

def get? (j : Json) (k : String) : Option Json :=
  match j with
  | obj kvs => kvs.lookup k
  | _ => none


partial def count : Json → Nat
  | arr xs => 1 + xs.foldl (fun n x => n + count x) 0
  | obj kvs => 1 + kvs.foldl (fun n (_, x) => n + count x) 0
  | _ => 1

end Json

def lcg (s : UInt64) : UInt64 := s * 6364136223846793005 + 1442695040888963407

def coord (s : UInt64) : Int := ((s >>> 33).toNat % 200000 : Nat) - (100000 : Int)

def next : StateM UInt64 UInt64 :=
  modifyGet fun s => let s := lcg s; (s, s)

def record : StateM UInt64 String := do
  let x ← next
  let y ← next
  let z ← next
  let name ← next
  return s!"\n  \{\"x\": {coord x}, \"y\": {coord y}, \"z\": {coord z}, \"name\": \"n{(name >>> 33).toNat % 1000}\\t\\\"q\\\"\", \"opts\": \{\"1\": [1, true, null]}}"

def generate (n : Nat) : String :=
  let records := ((List.range n).mapM fun _ => record).run' 42
  "{\"coordinates\":[" ++ ",".intercalate records ++ "\n], \"info\": \"some info\"}"

structure Sums where
  x : Int
  y : Int
  z : Int
  names : Nat

def Sums.add (a b : Sums) : Sums := ⟨a.x + b.x, a.y + b.y, a.z + b.z, a.names + b.names⟩

def Sums.ofRecord? (c : Json) : Option Sums :=
  match c.get? "x", c.get? "y", c.get? "z", c.get? "name" with
  | some (.num x), some (.num y), some (.num z), some (.str name) => some ⟨x, y, z, name.length⟩
  | _, _, _, _ => none

def query (root : Json) : Except String Sums := do
  let some (.arr coords) := root.get? "coordinates" | throw "no coordinates"
  let some sums := coords.mapM Sums.ofRecord? | throw "bad record"
  return sums.foldl Sums.add ⟨0, 0, 0, 0⟩

def main (args : List String) : IO UInt32 := do
  let n := (args.head?.bind String.toNat?).getD 1000
  match Json.parse (generate n) >>= fun root => (·, root.count) <$> query root with
  | .error e => IO.eprintln s!"error: {e}"; return 1
  | .ok (s, nodes) => IO.println s!"{n} {s.x} {s.y} {s.z} {s.names} {nodes}"; return 0
