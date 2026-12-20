/-! Lower bound for docs/design/lists-closures-monads.md §Lists, closures and monads (task #292): ParserDriver.lean's grammar written first-order on the `String` with a
byte position, as a Rust programmer would: no parser values, no `Parser.Result`, `String.Slice` or `Option Char` cell per token, no position
revalidation on backtracking (`Stream.setPosition`), fields built by `String.push`. This is below what the design reaches on the library's
code (the stream and its validation are the library's); it bounds the whole gap. Same output as ParserDriver.lean. -/

/-- The body of a quoted field from `p`: `""` is a quote; stops at a lone quote or the end. -/
partial def quotedGo (t : String) (p : String.Pos.Raw) (acc : String) : String × String.Pos.Raw :=
  if p.atEnd t then (acc, p) else
  let c := p.get t
  if c == '"' then
    let q := p.next t
    if !q.atEnd t && q.get t == '"' then quotedGo t (q.next t) (acc.push '"') else (acc, p)
  else quotedGo t (p.next t) (acc.push c)

partial def bareGo (t : String) (p : String.Pos.Raw) (acc : String) : String × String.Pos.Raw :=
  if p.atEnd t then (acc, p) else
  let c := p.get t
  if c != ',' && c != '\n' && c != '"' then bareGo t (p.next t) (acc.push c) else (acc, p)

/-- `first [quoted, bare]`: a quoted field needs both quotes, else the field is bare from `p`. -/
def field (t : String) (p : String.Pos.Raw) : String × String.Pos.Raw :=
  if !p.atEnd t && p.get t == '"' then
    let (f, q) := quotedGo t (p.next t) ""
    if !q.atEnd t && q.get t == '"' then (f, q.next t) else bareGo t p ""
  else bareGo t p ""

/-- `sepBy1 (char ',') field` after its first field. -/
partial def rowGo (t : String) (p : String.Pos.Raw) (acc : Array String) : Array String × String.Pos.Raw :=
  if !p.atEnd t && p.get t == ',' then
    let (f, q) := field t (p.next t)
    rowGo t q (acc.push f)
  else (acc, p)

/-- `takeMany (row <* char '\n') <* endOfInput`. -/
partial def fileGo (t : String) (p : String.Pos.Raw) (acc : Array (Array String)) : Option (Array (Array String)) :=
  let (f, q) := field t p
  let (r, q) := rowGo t q #[f]
  if !q.atEnd t && q.get t == '\n' then fileGo t (q.next t) (acc.push r)
  else if p.atEnd t then some acc else none

def lcg (x : UInt64) : UInt64 := x * 6364136223846793005 + 1442695040888963407
def fnv (s : String) (h : UInt64) : UInt64 := s.foldl (fun h c => (h ^^^ c.toNat.toUInt64) * 1099511628211) h
def words : Array String := #["alpha", "beta", "gamma", "delta", "epsilon", "zeta", "eta", "theta"]

def genRow (i : Nat) (r : UInt64) : String × UInt64 :=
  let r1 := lcg r; let r2 := lcg r1; let r3 := lcg r2
  let w (r : UInt64) := words[(r >>> 33).toNat % words.size]!
  (toString i ++ "," ++ w r1 ++ "," ++ toString ((r2 >>> 20).toNat % 100000) ++ ",\"" ++ w r2 ++ ", \"\"" ++ w r3 ++ "\"\"\","
    ++ toString ((r3 >>> 40).toNat % 1000) ++ "," ++ w r3 ++ "\n", r3)

def main (args : List String) : IO UInt32 := do
  let n := (args.head? >>= String.toNat?).getD 20000
  let mut r : UInt64 := 5
  let mut text := ""
  for i in [0:n] do
    let (s, r') := genRow i r
    r := r'; text := text ++ s
  match fileGo text 0 #[] with
  | some rows =>
    let mut h : UInt64 := 14695981039346656037
    let mut fields := 0
    let mut bytes := 0
    for row in rows do
      for f in row do
        fields := fields + 1; bytes := bytes + f.utf8ByteSize; h := fnv f h
    IO.println s!"rows={rows.size} fields={fields} bytes={bytes} hash={h}"
    return 0
  | none => IO.eprintln "parse error: ()"; return 1
