/-! mat4: a chain of 4x4 matrix products. A matrix is an `Array (Array Float)` built by `Array.ofFn` (four rows of four);
P := P * R(i % 3) for i < N, the three R fixed rotations, and P is scaled back to unit norm of its first row every step.
Natural functional Lean: `a[i]![k]!` reads, `Array.ofFn` builds. Output: the bits of the sum of P's entries. -/
abbrev Mat := Array (Array Float)

def mul (a b : Mat) : Mat :=
  Array.ofFn (n := 4) fun i => Array.ofFn (n := 4) fun j =>
    a[i]![0]! * b[0]![j]! + a[i]![1]! * b[1]![j]! + a[i]![2]! * b[2]![j]! + a[i]![3]! * b[3]![j]!

def rot (c s : Float) (p q : Nat) : Mat :=
  Array.ofFn (n := 4) fun i => Array.ofFn (n := 4) fun j =>
    if i.val == p && j.val == p then c else if i.val == q && j.val == q then c
    else if i.val == p && j.val == q then -s else if i.val == q && j.val == p then s
    else if i.val == j.val then 1.0 else 0.0

def rots : Array Mat := #[rot 0.6 0.8 0 1, rot 0.28 0.96 1 2, rot 0.8 0.6 2 3]

def norm (a : Mat) : Mat :=
  let r := a[0]!
  let s := 1.0 / (r[0]! * r[0]! + r[1]! * r[1]! + r[2]! * r[2]! + r[3]! * r[3]!).sqrt
  a.map (·.map (· * s))

def main (args : List String) : IO Unit := do
  let n := (args.head?.bind String.toNat?).getD 100
  let mut p : Mat := Array.ofFn (n := 4) fun i => Array.ofFn (n := 4) fun j => (i.val * 4 + j.val + 1).toFloat
  for i in [0:n] do
    p := norm (mul p rots[i % 3]!)
  IO.println s!"{(p.foldl (fun s (r : Array Float) => r.foldl (· + ·) s) 0.0).toBits}"
