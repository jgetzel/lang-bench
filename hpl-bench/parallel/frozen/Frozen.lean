import LeanerPar

structure Item where
  id : Nat
  w : Float
  tags : Array Nat
  deriving Inhabited

def mkItems (n : Nat) : Array Item := (Array.range n).map fun i => { id := i, w := (i % 7).toFloat / 4.0, tags := #[i, i * 3 % 11] }

def gen (n : Nat) : FloatArray := Id.run do
  let mut a := FloatArray.emptyWithCapacity n
  for i in [0:n] do a := a.push (((i * 7) % 13).toFloat / 8.0)
  return a

def slot (x : Float) (n : Nat) : Nat := (x * 1024.0).toUInt64.toNat % n

@[noinline] def frozenRun (fz : LeanerPar.Frozen (Array Item)) (a : FloatArray) : FloatArray :=
  a.parMap fun x => let it := fz.val[slot x 100000]!; x + it.w + it.tags[1]!.toFloat

@[noinline] def countedRun (t : Array Item) (a : FloatArray) : FloatArray := Id.run do
  let mut r := a
  for i in [0:r.size] do
    let x := r[i]!
    let it := t[slot x 100000]!
    r := r.set! i (x + it.w + it.tags[1]!.toFloat)
  return r

def sum (a : FloatArray) : Float := Id.run do
  let mut s := 0.0
  for i in [0:a.size] do s := s + a[i]!
  return s

def main (args : List String) : IO Unit := do
  let mode := args.headD "frozen"
  let t := mkItems 100000
  let a := gen 1000000
  if mode == "setup" then IO.println s!"setup {sum a} {t.size}"
  else if mode == "frozenSetup" then
    let _ ← LeanerPar.freeze t
    IO.println s!"setup {sum a} {t.size}"
  else if mode == "counted" then IO.println s!"counted {sum (countedRun t a)}"
  else
    let fz ← LeanerPar.freeze t
    IO.println s!"frozen {sum (frozenRun fz a)}"
