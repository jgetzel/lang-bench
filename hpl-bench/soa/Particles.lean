structure Particle where
  x : Float
  y : Float
  z : Float
  vx : Float
  vy : Float
  vz : Float
  mass : Float
  id : UInt64
deriving Inhabited

def init (n : Nat) : Array Particle := Id.run do
  let mut a := Array.mkEmpty n
  for k in [0:n] do
    let f := k.toFloat
    a := a.push { x := f, y := 2 * f, z := 0, vx := 1 + f / 1000000, vy := 0.5, vz := -0.25, mass := 1, id := k.toUInt64 }
  return a

def drift (ps : Array Particle) (dt : Float) : Array Particle := Id.run do
  let mut ps := ps
  for i in [0:ps.size] do
    let p := ps[i]!
    ps := ps.set! i { p with x := p.x + dt * p.vx, y := p.y + dt * p.vy, z := p.z + dt * p.vz }
  return ps

def sumPos (ps : Array Particle) : Float := Id.run do
  let mut s := 0
  for i in [0:ps.size] do
    let p := ps[i]!
    s := s + p.x + p.y + p.z
  return s

def main (args : List String) : IO UInt32 := do
  let steps := (args.head?.bind String.toNat?).getD 200
  let mut ps := init 1000000
  let t0 ← IO.monoNanosNow
  for _ in [0:steps] do
    ps := drift ps 0.01
  let s := sumPos ps
  let t1 ← IO.monoNanosNow
  IO.println s!"{s.toBits} {t1 - t0}"
  return 0
