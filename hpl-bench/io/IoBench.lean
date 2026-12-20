@[extern "io_bench_ffi"] opaque ffiMix (x : UInt64) : IO UInt64

@[noinline] def kernel (buf : ByteArray) (sum : IO.Ref UInt64) (energy : IO.Ref Float) (hits : IO.Ref Nat)
    (hist : Array UInt64) : IO (Array UInt64) := do
  let mut hist := hist
  for i in [0:buf.size] do
    let b := buf[i]!
    sum.modify (· + b.toUInt64)
    energy.modify (· * 0.999 + b.toUInt64.toFloat)
    if b > 200 then hits.modify (· + 1)
    let m ← ffiMix (b.toUInt64 + i.toUInt64)
    let k := (m % 16).toNat
    hist := hist.set! k (hist[k]! + m)
  return hist

@[noinline] def gen (n : Nat) (seed : UInt64) : ByteArray := Id.run do
  let mut s := seed
  let mut a := ByteArray.emptyWithCapacity n
  for _ in [0:n] do
    s := s * 6364136223846793005 + 1442695040888963407
    a := a.push (s >>> 56).toUInt8
  return a

def main (args : List String) : IO UInt32 := do
  let n := (args.head?.bind String.toNat?).getD 10000000
  let buf := gen n 42
  let sum ← IO.mkRef (0 : UInt64)
  let energy ← IO.mkRef (0.0 : Float)
  let hits ← IO.mkRef (0 : Nat)
  let t0 ← IO.monoNanosNow
  let hist ← kernel buf sum energy hits (Array.replicate 16 0)
  let t1 ← IO.monoNanosNow
  let ck := hist.foldl (fun c h => c * 31 + h) ((← sum.get) + (← energy.get).toBits + (← hits.get).toUInt64)
  IO.println s!"{ck} {t1 - t0}"
  return 0
