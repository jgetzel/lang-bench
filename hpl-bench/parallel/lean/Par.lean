def fill (n seed : Nat) : FloatArray := Id.run do
  let mut a := FloatArray.emptyWithCapacity (n * n)
  for i in [0:n*n] do
    a := a.push (((i * 7 + seed) % 13).toFloat / 8.0)
  return a

def matmulRows (n : Nat) (a b : FloatArray) (i0 i1 : Nat) : FloatArray := Id.run do
  let rows := i1 - i0
  let mut c := (List.replicate (rows * n) 0.0).foldl FloatArray.push (FloatArray.emptyWithCapacity (rows * n))
  for i in [i0:i1] do
    for k in [0:n] do
      let aik := a[i * n + k]!
      for j in [0:n] do
        c := c.set! ((i - i0) * n + j) (c[(i - i0) * n + j]! + aik * b[k * n + j]!)
  return c

def heavyGo : Nat → Float → Float
  | 0, x => x
  | k + 1, x => heavyGo k (x * 1.0000001 + 0.5 / (1.0 + x * x))

def heavy (x : Float) : Float := heavyGo 64 x

def mapRange (a : FloatArray) (i0 i1 : Nat) : FloatArray := Id.run do
  let mut c := FloatArray.emptyWithCapacity (i1 - i0)
  for i in [i0:i1] do
    c := c.push (heavy a[i]!)
  return c

def join (parts : Array (Task FloatArray)) (cap : Nat) : FloatArray := Id.run do
  let mut r := FloatArray.emptyWithCapacity cap
  for t in parts do
    let p := t.get
    for i in [0:p.size] do
      r := r.push p[i]!
  return r

def par (total threads : Nat) (f : Nat → Nat → FloatArray) : FloatArray :=
  if threads == 0 then f 0 total else
  let parts := (Array.range threads).map fun t =>
    let lo := total * t / threads
    let hi := total * (t + 1) / threads
    Task.spawn fun _ => f lo hi
  join parts total

def main (args : List String) : IO UInt32 := do
  let kind := args.head!
  let threads := (args[1]?.bind String.toNat?).getD 0
  if kind == "matmul" then
    let n := (args[2]?.bind String.toNat?).getD 512
    let a := fill n (n + 1)
    let b := fill n (n + 2)
    let t0 ← IO.monoNanosNow
    let c := par n threads (fun lo hi => matmulRows n a b lo hi)
    let mut sum := 0.0
    for i in [0:n*n] do
      sum := sum + c[i]!
    let t1 ← IO.monoNanosNow
    IO.println s!"{sum.toBits} {t1 - t0}"
  else
    let n := (args[2]?.bind String.toNat?).getD 1048576
    let mut a := FloatArray.emptyWithCapacity n
    for i in [0:n] do
      a := a.push (((i * 7) % 13).toFloat / 8.0)
    let t0 ← IO.monoNanosNow
    let c := par n threads (fun lo hi => mapRange a lo hi)
    let mut sum := 0.0
    for i in [0:n] do
      sum := sum + c[i]!
    let t1 ← IO.monoNanosNow
    IO.println s!"{sum.toBits} {t1 - t0}"
  return 0
