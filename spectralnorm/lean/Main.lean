/-! spectral-norm. bench/lean/SpectralNorm.lean of high-perf-lean with the output of the Benchmarks Game's plain C program
spectralnorm.gcc-8 (../c/main.c). -/
def evalA (i j : Nat) : Float :=
  1.0 / (((i + j) * (i + j + 1) / 2 + i + 1).toFloat)

def mulAv (n : Nat) (v : FloatArray) : FloatArray := Id.run do
  let mut r := FloatArray.emptyWithCapacity n
  for i in [0:n] do
    let mut s := 0.0
    for j in [0:n] do
      s := s + evalA i j * v[j]!
    r := r.push s
  return r

def mulAtv (n : Nat) (v : FloatArray) : FloatArray := Id.run do
  let mut r := FloatArray.emptyWithCapacity n
  for i in [0:n] do
    let mut s := 0.0
    for j in [0:n] do
      s := s + evalA j i * v[j]!
    r := r.push s
  return r

def mulAtAv (n : Nat) (v : FloatArray) : FloatArray := mulAtv n (mulAv n v)

/-- `printf "%.9f"`. -/
def fmt9 (x : Float) : String :=
  let n := (x.abs * 1e9).round.toUInt64.toNat
  let frac := toString (n % 1000000000)
  (if x < 0 then "-" else "") ++ toString (n / 1000000000) ++ "." ++ "".pushn '0' (9 - frac.length) ++ frac

def main (args : List String) : IO Unit := do
  let n := (args.head?.bind String.toNat?).getD 100
  let mut u := (List.replicate n 1.0).foldl FloatArray.push (FloatArray.emptyWithCapacity n)
  let mut v := u
  for _ in [0:10] do
    v := mulAtAv n u
    u := mulAtAv n v
  let mut vbv := 0.0
  let mut vv := 0.0
  for i in [0:n] do
    vbv := vbv + u[i]! * v[i]!
    vv := vv + v[i]! * v[i]!
  IO.println (fmt9 (Float.sqrt (vbv / vv)))
