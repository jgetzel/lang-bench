import Acc
def mask : USize := 2097151
def empty : UInt64 := 0x100000

@[inline] def slot (k : UInt64) : USize :=
  let f := k ^^^ (k >>> 32)
  (f ^^^ (f >>> 16)).toUSize &&& mask

@[inline] def kAt (ks : FloatArray) (i : USize) : UInt64 := (rd ks i).toBits
@[inline] def put (a : FloatArray) (i : USize) (x : UInt64) : FloatArray := wr a i (Float.ofBits x)

partial def find (ks : FloatArray) (k : UInt64) (i : USize) : USize :=
  let c := kAt ks i
  if c == k || c == empty then i else find ks k ((i + 1) &&& mask)

partial def shift (ks vs : FloatArray) (i j : USize) : FloatArray × FloatArray :=
  let j := (j + 1) &&& mask
  let c := kAt ks j
  if c == empty then (put ks i empty, vs)
  else
    let h := slot c
    if (j - h) &&& mask >= (j - i) &&& mask then
      shift (put ks i c) (put vs i (rd vs j).toBits) j j
    else shift ks vs i j

partial def loop (n i : USize) (s : UInt64) (ks vs : FloatArray) (size : UInt64) : FloatArray × FloatArray × UInt64 :=
  if i < n then
    let s := s * 6364136223846793005 + 1442695040888963407
    let k := (s >>> 40) &&& 0xFFFFF
    let p := find ks k (slot k)
    let present := kAt ks p == k
    let v := (if present then (rd vs p).toBits else 0) + i.toUInt64
    if i % 4 == 3 then
      if present then
        let (ks, vs) := shift ks vs p p
        loop n (i + 1) s ks vs (size - 1)
      else loop n (i + 1) s ks vs size
    else
      loop n (i + 1) s (put ks p k) (put vs p v) (if present then size else size + 1)
  else (ks, vs, size)

partial def total (ks vs : FloatArray) (i : USize) (sum : UInt64) : UInt64 :=
  if i <= mask then
    let k := kAt ks i
    total ks vs (i + 1) (if k == empty then sum else sum + k * 31 + (rd vs i).toBits)
  else sum

def main (args : List String) : IO UInt32 := do
  let n := (args.head?.bind String.toNat?).getD 10000000
  let t0 ← IO.monoNanosNow
  let ks := FloatArray.mk (Array.replicate (mask.toNat + 1) (Float.ofBits empty))
  let vs := FloatArray.mk (Array.replicate (mask.toNat + 1) 0.0)
  let (ks, vs, size) := loop n.toUSize 0 (n.toUInt64 + 1) ks vs 0
  let sum := total ks vs 0 0
  let t1 ← IO.monoNanosNow
  IO.println s!"{sum * 1000003 + size} {t1 - t0}"
  return 0
