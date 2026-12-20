import LeanerSimd
open LeanerSimd

def fill (n : Nat) (seed : Nat) : FloatArray := Id.run do
  let mut a := FloatArray.emptyWithCapacity n
  for i in [0:n] do
    a := a.push (((i * 7 + seed) % 13).toFloat / 8.0)
  return a

def dot (a b : FloatArray) (off : Nat) : Float := Id.run do
  let mut acc := F64x4.splat 0.0
  for k in [0:a.size / 4 - 1] do
    acc := acc.add ((F64x4.load a (4 * k + off).toUSize).mul (F64x4.load b (4 * k + off).toUSize))
  return acc.hsum

def matmul (n : Nat) (a b : FloatArray) : FloatArray := Id.run do
  let mut c := FloatArray.emptyWithCapacity (n * n)
  for _ in [0:n * n] do c := c.push 0.0
  for i in [0:n] do
    for k in [0:n] do
      let aik := F64x4.splat (a.get! (i * n + k))
      for j in [0:n / 4] do
        let p := i * n + 4 * j
        c := F64x4.store c p.toUSize ((F64x4.load c p.toUSize).add (aik.mul (F64x4.load b (k * n + 4 * j).toUSize)))
  return c

def main (args : List String) : IO UInt32 := do
  let which := args.headD "dot"
  if which == "dot" then
    let n := (args.tail.head?.bind String.toNat?).getD 1048576
    let a := fill n 1
    let b := fill n 2
    let rounds := (args.drop 2).head?.bind String.toNat? |>.getD 50
    let t0 ← IO.monoNanosNow
    let mut acc := 0.0
    for r in [0:rounds] do
      acc := acc + dot a b (r % 4) + r.toFloat
    let t1 ← IO.monoNanosNow
    IO.println s!"{acc.toBits} {t1 - t0}"
  else
    let n := (args.tail.head?.bind String.toNat?).getD 512
    let a := fill (n * n) (n + 1)
    let b := fill (n * n) (n + 2)
    let rounds := (args.drop 2).head?.bind String.toNat? |>.getD 1
    let t0 ← IO.monoNanosNow
    let mut sum := 0.0
    for _ in [0:rounds] do
      let c := matmul n a b
      sum := 0.0
      for i in [0:n * n] do
        sum := sum + c.get! i
    let t1 ← IO.monoNanosNow
    IO.println s!"{sum.toBits} {t1 - t0}"
  return 0
