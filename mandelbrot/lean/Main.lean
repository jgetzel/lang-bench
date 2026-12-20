/-! mandelbrot. Same work as the Benchmarks Game's plain C program mandelbrot.gcc-8 (../c/main.c): the bitmap as PBM (P4). -/

def mandelbrot (w : Nat) : ByteArray := Id.run do
  let wf := w.toFloat
  let mut out := ByteArray.emptyWithCapacity (w * ((w + 7) / 8))
  for y in [0:w] do
    let ci := 2.0 * y.toFloat / wf - 1.0
    let mut byteAcc : UInt8 := 0
    let mut bitNum := 0
    for x in [0:w] do
      let cr := 2.0 * x.toFloat / wf - 1.5
      let mut zr := 0.0
      let mut zi := 0.0
      let mut tr := 0.0
      let mut ti := 0.0
      let mut i := 0
      while i < 50 && tr + ti <= 4.0 do
        zi := 2.0 * zr * zi + ci
        zr := tr - ti + cr
        tr := zr * zr
        ti := zi * zi
        i := i + 1
      byteAcc := (byteAcc <<< 1) ||| (if tr + ti <= 4.0 then 1 else 0)
      bitNum := bitNum + 1
      if bitNum == 8 then
        out := out.push byteAcc
        byteAcc := 0
        bitNum := 0
      else if x == w - 1 then
        out := out.push (byteAcc <<< (8 - w % 8).toUInt8)
        byteAcc := 0
        bitNum := 0
  return out

def main (args : List String) : IO Unit := do
  let w := (args.head?.bind String.toNat?).getD 200
  let stdout ← IO.getStdout
  stdout.putStr s!"P4\n{w} {w}\n"
  stdout.write (mandelbrot w)
