import Acc
def pi : Float := 3.141592653589793
def solarMass : Float := 4 * pi * pi
def dpy : Float := 365.24

def initP : FloatArray := FloatArray.mk #[
  0, 0, 0, 0, 0, 0, solarMass,
  4.84143144246472090e+00, -1.16032004402742839e+00, -1.03622044471123109e-01,
  1.66007664274403694e-03*dpy, 7.69901118419740425e-03*dpy, -6.90460016972063023e-05*dpy,
  9.54791938424326609e-04*solarMass,
  8.34336671824457987e+00, 4.12479856412430479e+00, -4.03523417114321381e-01,
  -2.76742510726862411e-03*dpy, 4.99852801234917238e-03*dpy, 2.30417297573763929e-05*dpy,
  2.85885980666130812e-04*solarMass,
  1.28943695621391310e+01, -1.51111514016986312e+01, -2.23307578892655734e-01,
  2.96460137564761618e-03*dpy, 2.37847173959480950e-03*dpy, -2.96589568540237556e-05*dpy,
  4.36624404335156298e-05*solarMass,
  1.53796971148509165e+01, -2.59193146099879641e+01, 1.79258772950371181e-01,
  2.68067772490389322e-03*dpy, 1.62824170038242295e-03*dpy, -9.51592254519715870e-05*dpy,
  5.15138902046611451e-05*solarMass]

partial def momentum (p : FloatArray) (i n : USize) (px py pz : Float) : FloatArray :=
  if i < n then
    let b := i * 7
    momentum p (i + 1) n (px + rd p (b + 3) * rd p (b + 6)) (py + rd p (b + 4) * rd p (b + 6))
      (pz + rd p (b + 5) * rd p (b + 6))
  else
    wr (wr (wr p 3 (-px / solarMass)) 4 (-py / solarMass)) 5 (-pz / solarMass)

partial def inner (p : FloatArray) (dt : Float) (n i j : USize) : FloatArray :=
  if j < n then
    let bi := i * 7
    let bj := j * 7
    let dx := rd p bi - rd p bj
    let dy := rd p (bi + 1) - rd p (bj + 1)
    let dz := rd p (bi + 2) - rd p (bj + 2)
    let d2 := dx*dx + dy*dy + dz*dz
    let mag := dt / (d2 * d2.sqrt)
    let mi := rd p (bi + 6)
    let mj := rd p (bj + 6)
    let p := wr p (bi + 3) (rd p (bi + 3) - dx * mj * mag)
    let p := wr p (bi + 4) (rd p (bi + 4) - dy * mj * mag)
    let p := wr p (bi + 5) (rd p (bi + 5) - dz * mj * mag)
    let p := wr p (bj + 3) (rd p (bj + 3) + dx * mi * mag)
    let p := wr p (bj + 4) (rd p (bj + 4) + dy * mi * mag)
    let p := wr p (bj + 5) (rd p (bj + 5) + dz * mi * mag)
    inner p dt n i (j + 1)
  else p

partial def outer (p : FloatArray) (dt : Float) (n i : USize) : FloatArray :=
  if i < n then outer (inner p dt n i (i + 1)) dt n (i + 1) else p

partial def move (p : FloatArray) (dt : Float) (n i : USize) : FloatArray :=
  if i < n then
    let b := i * 7
    let p := wr p b (rd p b + dt * rd p (b + 3))
    let p := wr p (b + 1) (rd p (b + 1) + dt * rd p (b + 4))
    let p := wr p (b + 2) (rd p (b + 2) + dt * rd p (b + 5))
    move p dt n (i + 1)
  else p

def advance (p : FloatArray) (dt : Float) : FloatArray :=
  let n : USize := 5
  move (outer p dt n 0) dt n 0

partial def steps (p : FloatArray) (k : USize) : FloatArray :=
  if k == 0 then p else steps (advance p 0.01) (k - 1)

partial def eInner (p : FloatArray) (n i j : USize) (e : Float) : Float :=
  if j < n then
    let bi := i * 7
    let bj := j * 7
    let dx := rd p bi - rd p bj
    let dy := rd p (bi + 1) - rd p (bj + 1)
    let dz := rd p (bi + 2) - rd p (bj + 2)
    eInner p n i (j + 1) (e - rd p (bi + 6) * rd p (bj + 6) / (dx*dx + dy*dy + dz*dz).sqrt)
  else e

partial def eOuter (p : FloatArray) (n i : USize) (e : Float) : Float :=
  if i < n then
    let b := i * 7
    let vx := rd p (b + 3)
    let vy := rd p (b + 4)
    let vz := rd p (b + 5)
    let e := e + 0.5 * rd p (b + 6) * (vx*vx + vy*vy + vz*vz)
    eOuter p n (i + 1) (eInner p n i (i + 1) e)
  else e

def main (args : List String) : IO UInt32 := do
  let n := (args.head?.bind String.toNat?).getD 5000000
  let t0 ← IO.monoNanosNow
  let p := steps (momentum initP 0 5 0 0 0) n.toUSize
  let e := eOuter p 5 0 0
  let t1 ← IO.monoNanosNow
  IO.println s!"{e.toBits} {t1 - t0}"
  return 0
