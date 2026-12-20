/-! spectral-norm in functional style: vectors are `Array Float`, a matrix row is a mapped range and every product is
`zipWith` then a fold. The sums run in the order of ../lean/Main.lean, so the output is the same to the last digit. -/

def evalA (i j : Nat) : Float :=
  1.0 / (((i + j) * (i + j + 1) / 2 + i + 1).toFloat)

def dot (u v : Array Float) : Float :=
  (Array.zipWith (· * ·) u v).foldl (· + ·) 0.0

def mulAv (v : Array Float) : Array Float :=
  (Array.range v.size).map fun i => dot ((Array.range v.size).map (evalA i)) v

def mulAtv (v : Array Float) : Array Float :=
  (Array.range v.size).map fun i => dot ((Array.range v.size).map (evalA · i)) v

def mulAtAv (v : Array Float) : Array Float := mulAtv (mulAv v)

/-- `printf "%.9f"`. -/
def fmt9 (x : Float) : String :=
  let n := (x.abs * 1e9).round.toUInt64.toNat
  let frac := toString (n % 1000000000)
  (if x < 0 then "-" else "") ++ toString (n / 1000000000) ++ "." ++ "".pushn '0' (9 - frac.length) ++ frac

def main (args : List String) : IO Unit := do
  let n := (args.head?.bind String.toNat?).getD 100
  let ones := Array.replicate n 1.0
  let (u, v) := Nat.repeat (fun (u, _) => let v := mulAtAv u; (mulAtAv v, v)) 10 (ones, ones)
  IO.println (fmt9 (Float.sqrt (dot u v / dot v v)))
