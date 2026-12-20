import Acc
def fill (n : Nat) (seed : Nat) : FloatArray := Id.run do
  let mut a := FloatArray.emptyWithCapacity (n * n)
  for i in [0:n*n] do
    a := a.push (((i * 7 + seed) % 13).toFloat / 8.0)
  return a

partial def jLoop (n : USize) (b : FloatArray) (c : FloatArray) (aik : Float) (cr br j : USize) : FloatArray :=
  if j < n then
    jLoop n b (wr c (cr + j) (rd c (cr + j) + aik * rd b (br + j))) aik cr br (j + 1)
  else c

partial def kLoop (n : USize) (a b : FloatArray) (c : FloatArray) (i k : USize) : FloatArray :=
  if k < n then kLoop n a b (jLoop n b c (rd a (i * n + k)) (i * n) (k * n) 0) i (k + 1) else c

partial def iLoop (n : USize) (a b : FloatArray) (c : FloatArray) (i : USize) : FloatArray :=
  if i < n then iLoop n a b (kLoop n a b c i 0) (i + 1) else c

partial def sumLoop (c : FloatArray) (i m : USize) (s : Float) : Float :=
  if i < m then sumLoop c (i + 1) m (s + rd c i) else s

def main (args : List String) : IO UInt32 := do
  let n := (args.head?.bind String.toNat?).getD 512
  let a := fill n (n + 1)
  let b := fill n (n + 2)
  let t0 ← IO.monoNanosNow
  let c := iLoop n.toUSize a b (FloatArray.mk (Array.replicate (n * n) 0.0)) 0
  let sum := sumLoop c 0 (n * n).toUSize 0.0
  let t1 ← IO.monoNanosNow
  IO.println s!"{sum.toBits} {t1 - t0}"
  return 0
