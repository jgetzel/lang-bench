/-! vec3, `lean-arr` style: the program of ../lean/Main.lean with a 3-vector as an `Array Float` built by `#[x, y, z]`. -/
abbrev V3 := Array Float

def add (a b : V3) : V3 := #[a[0]! + b[0]!, a[1]! + b[1]!, a[2]! + b[2]!]
def scale (s : Float) (a : V3) : V3 := #[s * a[0]!, s * a[1]!, s * a[2]!]
def dot (a b : V3) : Float := a[0]! * b[0]! + a[1]! * b[1]! + a[2]! * b[2]!

structure Particle where
  pos : V3
  vel : V3

def accel (p : V3) : V3 :=
  let r2 := dot p p + 0.01
  scale (-1.0 / (r2 * r2.sqrt)) p

def step (dt : Float) (q : Particle) : Particle :=
  let v := add q.vel (scale dt (accel q.pos))
  { pos := add q.pos (scale dt v), vel := v }

def init (k : Nat) : Array Particle :=
  Array.ofFn (n := k) fun i =>
    let x := (i.val % 17).toFloat - 8.0
    let y := (i.val % 13).toFloat - 5.5
    let z := (i.val % 11).toFloat * 0.25 + 1.0
    { pos := #[x, y, z], vel := #[y * 0.1, x * -0.1, 0.05] }

def sum3 (s : Float) (a : V3) : Float := s + a[0]! + a[1]! + a[2]!

def main (args : List String) : IO Unit := do
  let n := (args.head?.bind String.toNat?).getD 100
  let mut ps := init 1000
  for _ in [0:n] do
    ps := ps.map (step 0.001)
  IO.println s!"{(ps.foldl (fun s q => sum3 s q.pos) 0.0).toBits} {(ps.foldl (fun s q => sum3 s q.vel) 0.0).toBits}"
