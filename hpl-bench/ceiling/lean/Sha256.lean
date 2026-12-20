import Acc
def K : Array UInt32 := #[
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2]

@[inline] def rotr (x : UInt32) (n : UInt32) : UInt32 := (x >>> n) ||| (x <<< (32 - n))

partial def load (w : Array UInt32) (data : ByteArray) (off i : USize) : Array UInt32 :=
  if i < 16 then
    let b := off + 4 * i
    load (wrA w i ((rdB data b).toUInt32 <<< 24 ||| (rdB data (b+1)).toUInt32 <<< 16 ||| (rdB data (b+2)).toUInt32 <<< 8 ||| (rdB data (b+3)).toUInt32))
      data off (i + 1)
  else w

partial def sched (w : Array UInt32) (i : USize) : Array UInt32 :=
  if i < 64 then
    let s0 := rotr (rdA w (i-15)) 7 ^^^ rotr (rdA w (i-15)) 18 ^^^ (rdA w (i-15) >>> 3)
    let s1 := rotr (rdA w (i-2)) 17 ^^^ rotr (rdA w (i-2)) 19 ^^^ (rdA w (i-2) >>> 10)
    sched (wrA w i (rdA w (i-16) + s0 + rdA w (i-7) + s1)) (i + 1)
  else w

structure H where
  a : UInt32
  b : UInt32
  c : UInt32
  d : UInt32
  e : UInt32
  f : UInt32
  g : UInt32
  h : UInt32
deriving Inhabited

partial def rounds (w : Array UInt32) (i : USize) (a b c d e f g hh : UInt32) : H :=
  if i < 64 then
    let S1 := rotr e 6 ^^^ rotr e 11 ^^^ rotr e 25
    let ch := (e &&& f) ^^^ (~~~e &&& g)
    let t1 := hh + S1 + ch + rdA K i + rdA w i
    let S0 := rotr a 2 ^^^ rotr a 13 ^^^ rotr a 22
    let maj := (a &&& b) ^^^ (a &&& c) ^^^ (b &&& c)
    let t2 := S0 + maj
    rounds w (i + 1) (t1 + t2) a b c (d + t1) e f g
  else ⟨a, b, c, d, e, f, g, hh⟩

partial def blocks (w : Array UInt32) (data : ByteArray) (off lim : USize) (h : H) : H :=
  if off < lim then
    let w := sched (load w data off 0) 16
    let r : H := rounds w 0 h.a h.b h.c h.d h.e h.f h.g h.h
    blocks w data (off + 64) lim
      ⟨h.a + r.a, h.b + r.b, h.c + r.c, h.d + r.d, h.e + r.e, h.f + r.f, h.g + r.g, h.h + r.h⟩
  else h

def sha256 (msg : ByteArray) : UInt32 × UInt32 := Id.run do
  let w : Array UInt32 := Array.replicate 64 0
  let h0 : H := ⟨0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19⟩
  let full := msg.size / 64
  let h := blocks w msg 0 (full * 64).toUSize h0
  let mut tail := msg.extract (full * 64) msg.size
  tail := tail.push 0x80
  while tail.size % 64 != 56 do
    tail := tail.push 0
  let bits := msg.size.toUInt64 * 8
  for i in [0:8] do
    tail := tail.push ((bits >>> (8 * (7 - i).toUInt64)).toUInt8)
  let h := blocks w tail 0 tail.size.toUSize h
  return (h.a, h.b)

def main (args : List String) : IO UInt32 := do
  if (sha256 "abc".toUTF8).1 != 0xba7816bf then
    IO.eprintln "self-check failed"
    return 1
  let n := (args.head?.bind String.toNat?).getD 16777216
  let mut buf := ByteArray.emptyWithCapacity n
  let mut s : UInt64 := n.toUInt64 + 1
  for _ in [0:n] do
    s := s * 6364136223846793005 + 1442695040888963407
    buf := buf.push (s >>> 56).toUInt8
  let t0 ← IO.monoNanosNow
  let (h0, h1) := sha256 buf
  let t1 ← IO.monoNanosNow
  IO.println s!"{(h0.toUInt64 <<< 32) ||| h1.toUInt64} {t1 - t0}"
  return 0
