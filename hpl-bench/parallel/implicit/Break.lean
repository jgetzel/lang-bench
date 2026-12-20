def heavyGo : Nat → Float → Float
  | 0, x => x
  | k + 1, x => heavyGo k (x * 1.0000001 + 0.5 / (1.0 + x * x))

@[noinline] def sweepRange (a : FloatArray) (k : Nat) (seed : Float) (i0 i1 : Nat) : FloatArray := Id.run do
  let mut c := FloatArray.emptyWithCapacity (i1 - i0)
  for i in [i0:i1] do
    c := c.push (heavyGo k (a[i]! + seed))
  return c

@[noinline] def cheapRange (a : FloatArray) (seed : Float) (i0 i1 : Nat) : FloatArray := Id.run do
  let mut c := FloatArray.emptyWithCapacity (i1 - i0)
  for i in [i0:i1] do
    c := c.push (a[i]! * 2.0 + seed)
  return c

@[noinline] def parseRange (ls : Array String) (seed : Nat) (i0 i1 : Nat) : FloatArray := Id.run do
  let mut c := FloatArray.emptyWithCapacity (i1 - i0)
  for i in [i0:i1] do
    let s := ls[i]!
    let mut acc := seed
    for ch in s.toList do
      if ch.isDigit then acc := acc * 10 + (ch.toNat - 48) % 1000003 else acc := acc % 1000003 + 1
    c := c.push acc.toFloat
  return c

@[noinline] def nbodyRange (xs ys zs ms : FloatArray) (seed : Float) (i0 i1 : Nat) : FloatArray := Id.run do
  let n := xs.size
  let mut c := FloatArray.emptyWithCapacity (i1 - i0)
  for i in [i0:i1] do
    let xi := xs[i]! + seed
    let yi := ys[i]!
    let zi := zs[i]!
    let mut s := 0.0
    for j in [0:n] do
      let dx := xs[j]! - xi
      let dy := ys[j]! - yi
      let dz := zs[j]! - zi
      let d2 := dx*dx + dy*dy + dz*dz + 0.01
      s := s + ms[j]! / (d2 * Float.sqrt d2)
    c := c.push s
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
  join ((Array.range threads).map fun t =>
    Task.spawn fun _ => f (total * t / threads) (total * (t + 1) / threads)) total

def checksum (c : FloatArray) : UInt64 := Id.run do
  let mut s := 0.0
  for i in [0:c.size] do s := s + c[i]!
  return s.toBits

def main (args : List String) : IO UInt32 := do
  let kind := args.head!
  let threads := (args[1]?.bind String.toNat?).getD 0
  let n := (args[2]?.bind String.toNat?).getD 1000
  let k := (args[3]?.bind String.toNat?).getD 1
  let a := (Array.range n).foldl (fun (a : FloatArray) i => a.push (((i * 7) % 13).toFloat / 8.0)) FloatArray.empty
  let ls : Array String := (Array.range n).map fun i => s!"{i * 7919 % 100003} {i % 97} x{i}"
  let cs := a.push 1.0 |>.size
  let _ := cs
  let probe ← (do
    let t0 ← IO.monoNanosNow
    let pc := checksum (par n threads fun lo hi => match kind with
      | "sweep" => sweepRange a k 0.0 lo hi | "cheap" => cheapRange a 0.0 lo hi
      | "parse" => parseRange ls 0 lo hi | _ => nbodyRange a a a a 0.0 lo hi)
    let t1 ← IO.monoNanosNow
    pure (t1 - t0 + (if pc == 1 then 1 else 0)))
  let reps := max 5 (min 2000 (20000000 / (probe + 1)))
  let mut best : Nat := 1000000000000
  let mut ck : UInt64 := 0
  for r in [0:reps] do
    let seed := r.toFloat * 0.0
    let seedN := r * 0
    let t0 ← IO.monoNanosNow
    let c := par n threads fun lo hi => match kind with
      | "sweep" => sweepRange a k seed lo hi
      | "cheap" => cheapRange a seed lo hi
      | "parse" => parseRange ls seedN lo hi
      | _ => nbodyRange a a a a seed lo hi
    let cks := checksum c
    let t1 ← IO.monoNanosNow
    ck := cks
    if t1 - t0 < best then best := t1 - t0
  IO.println s!"{kind} lean {threads} {n} {k} {best} {ck}"
  return 0
