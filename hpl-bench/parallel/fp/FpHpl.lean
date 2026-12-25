import LeanerPar
open LeanerPar

def f (x : Float) : Float := x * 1.0000001 + 0.5

@[noinline] def step (a : FloatArray) : FloatArray := a.parMap f

def run (n reps : Nat) : IO UInt32 := do
  let mut a := FloatArray.emptyWithCapacity n
  for i in [0:n] do
    a := a.push (((i * 7) % 13).toFloat / 8.0)
  let t0 ← IO.monoNanosNow
  for _ in [0:reps] do
    a := step a
  let t1 ← IO.monoNanosNow
  let mut sum := 0.0
  for i in [0:n] do
    sum := sum + a[i]!
  IO.println s!"{sum.toBits} {t1 - t0}"
  return 0

def main (args : List String) : IO UInt32 :=
  match args.head? with
  | some "matmul-j" => run 512 20000
  | some "nbody-update" => run 5 200000
  | some "sha-load" => run 16 200000
  | _ => do IO.eprintln "usage: fphpl matmul-j|nbody-update|sha-load"; return 2
