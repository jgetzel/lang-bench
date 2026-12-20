/-! mandelbrot in functional style: the bitmap is a `flatMap` over the rows, a row is a map over its bytes, a byte is a fold
over its eight points and the iteration is a recursion. Same arithmetic per point as ../lean/Main.lean. -/

/-- Whether `z := z² + c` from 0 stays within radius 2 for 50 steps. -/
def inSet (cr ci : Float) : Bool :=
  go 50 0.0 0.0
where
  go : Nat → Float → Float → Bool
    | 0, zr, zi => zr * zr + zi * zi <= 4.0
    | k + 1, zr, zi =>
      let tr := zr * zr
      let ti := zi * zi
      if tr + ti <= 4.0 then go k (tr - ti + cr) (2.0 * zr * zi + ci) else false

/-- Row `y` of the `w` x `w` bitmap, eight points per byte, the last byte padded with zeros. -/
def row (w y : Nat) : Array UInt8 :=
  let ci := 2.0 * y.toFloat / w.toFloat - 1.0
  let bit (x : Nat) : UInt8 := if x < w && inSet (2.0 * x.toFloat / w.toFloat - 1.5) ci then 1 else 0
  (Array.range ((w + 7) / 8)).map fun b => (List.range 8).foldl (fun acc k => (acc <<< 1) ||| bit (8 * b + k)) 0

def mandelbrot (w : Nat) : ByteArray :=
  ⟨(Array.range w).flatMap (row w)⟩

def main (args : List String) : IO Unit := do
  let w := (args.head?.bind String.toNat?).getD 200
  let stdout ← IO.getStdout
  stdout.putStr s!"P4\n{w} {w}\n"
  stdout.write (mandelbrot w)
