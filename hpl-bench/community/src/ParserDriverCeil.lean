import Parser.Basic
import Parser.Char.Basic
import Parser.Char.Numeric
/-! Ceiling for docs/design/lists-closures-monads.md §Lists, closures and monads (task #292): ParserDriver.lean with `Parser.first` specialised by hand on its literal
list of two parsers (`first.go` unrolled, so both alternatives are direct calls and no list of closures exists). Nothing else differs:
the library's `takeMany`, `sepBy1`, `char`, `tokenFilter` and the stream are used as before. Same output as ParserDriver.lean. -/
open Parser Char

abbrev P := Parser Unit String.Slice Char

/-- `first [p, q]` (default `combine`) after unrolling `first.go` over the two cells. -/
@[inline] def first2 (p q : P α) : P α := fun s =>
  let savePos := Stream.getPosition s
  match p s with
  | .ok s v => .ok s v
  | .error s _ =>
    let s := Stream.setPosition s savePos
    let savePos := Stream.getPosition s
    match q s with
    | .ok s v => .ok s v
    | .error s _ => .error (Stream.setPosition s savePos) ()

def quoted : P String := do
  let _ ← char '"'
  let cs ← takeMany (first2 (char '"' *> char '"') (tokenFilter (· != '"')))
  let _ ← char '"'
  return String.ofList cs.toList

def bare : P String := do
  let cs ← takeMany (tokenFilter fun c => c != ',' && c != '\n' && c != '"')
  return String.ofList cs.toList

def field : P String := first2 quoted bare
def row : P (Array String) := sepBy1 (char ',') field
def file : P (Array (Array String)) := takeMany (row <* char (Char.ofNat 10)) <* endOfInput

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
  match file.run text.toSlice with
  | .ok _ rows =>
    let mut h : UInt64 := 14695981039346656037
    let mut fields := 0
    let mut bytes := 0
    for row in rows do
      for f in row do
        fields := fields + 1; bytes := bytes + f.utf8ByteSize; h := fnv f h
    IO.println s!"rows={rows.size} fields={fields} bytes={bytes} hash={h}"
    return 0
  | .error _ e => IO.eprintln s!"parse error: {e}"; return 1
