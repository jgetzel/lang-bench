import Parser.Basic
import Parser.Char.Basic
import Parser.Char.Numeric
/-! lean4-parser (fgdorais): a CSV reader built from its combinators on String.Slice. Output matches rust/src/bin/pcsv.rs (csv crate). -/
open Parser Char

abbrev P := Parser Unit String.Slice Char

def quoted : P String := do
  let _ ← char '"'
  let cs ← takeMany (first [(char '"' *> char '"'), tokenFilter (· != '"')])
  let _ ← char '"'
  return String.ofList cs.toList

def bare : P String := do
  let cs ← takeMany (tokenFilter fun c => c != ',' && c != '\n' && c != '"')
  return String.ofList cs.toList

def field : P String := first [quoted, bare]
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
