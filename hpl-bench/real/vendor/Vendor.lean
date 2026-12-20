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
