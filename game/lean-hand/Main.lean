module
public import Leaner.Annot
public import Leaner.Annot.CLayout

/-! Entity simulation ("bunnymark" without drawing), hand-shaped for hpl: the ball step, `warm`, `total` and `render` of
high-perf-lean's bench/fgame/Hand.lean on a generated tile map (rules: ../c/main.c). The arrays are owned by the loop, never in
a structure, and updated by index; `Ent` is `@[c_layout]`, so hpl keeps the balls as flat 24-byte records. Same output as
../lean/Main.lean. Needs hpl's `Leaner.Annot` library on LEAN_PATH (run.sh takes it from beside the hpl binary). -/

public section

/-- `kind`: 0 empty slot, 8 ball. `t`: a colour, kept over a respawn. -/
@[c_layout] structure Ent where
  x : Float32
  y : Float32
  vx : Float32
  vy : Float32
  t : Float32
  kind : UInt32
  deriving Inhabited

def LW : Nat := 80
def LH : Nat := 18
def T : Float32 := 32.0
def BS : Float32 := 6.0
def DT : Float32 := 1.0 / 120.0

def rnd (r : UInt32) : UInt32 :=
  let r := r ^^^ (r <<< 13)
  let r := r ^^^ (r >>> 17)
  r ^^^ (r <<< 5)

/-- In [0,1). -/
def unit (r : UInt32) : Float32 := (r >>> 8).toFloat32 / 16777216.0

/-- Floor with holes, platforms, pillars. -/
def solidTile (c r : Nat) : Bool := (r >= 16 && c % 20 < 17) || (r == 11 && c % 16 < 5) || (r >= 13 && c % 32 == 30)

def mkTiles : ByteArray := ByteArray.mk ((Array.range (LW * LH)).map fun i => if solidTile (i % LW) (i / LW) then 1 else 0)

def tileIx (x y : Float32) : Nat := (y / T).toUInt32.toNat * LW + (x / T).toUInt32.toNat

/-- Left and right of the level is solid, above and below is air. -/
def solid (tiles : ByteArray) (x y : Float32) : Bool :=
  if x < 0.0 || x >= LW.toFloat32 * T then true
  else if y < 0.0 || y >= LH.toFloat32 * T then false
  else tiles[tileIx x y]! == 1

def tileLeft (v : Float32) : Float32 := (v / T).floor * T

def spawnBall (r : UInt32) : Ent :=
  let r1 := rnd r
  let r2 := rnd r1
  { x := unit r * (LW.toFloat32 * T - BS), y := unit r1 * 160.0, vx := (unit r2 - 0.5) * 240.0, vy := 0.0, t := unit (rnd r2), kind := 8 }

/-- A ball: gravity, turns at walls, bounces off floors with a random kick, respawns at the top when it falls out. -/
def ball (tiles : ByteArray) (e : Ent) (r : UInt32) : Ent :=
  let vy := min 900.0 (e.vy + 900.0 * DT)
  let nx := e.x + e.vx * DT
  let hitx := solid tiles (if e.vx > 0.0 then nx + BS else nx) (e.y + BS * 0.5)
  let x := if hitx then e.x else nx
  let vx := if hitx then -e.vx else e.vx
  let ny := e.y + vy * DT
  if ny > LH.toFloat32 * T then { spawnBall r with t := e.t }
  else if vy > 0.0 && solid tiles (x + BS * 0.5) (ny + BS) then
    { e with x := x, y := tileLeft (ny + BS) - BS, vx := vx, vy := -(250.0 + unit r * 350.0) }
  else if vy < 0.0 && solid tiles (x + BS * 0.5) ny then { e with x := x, vx := vx, vy := 0.0 }
  else { e with x := x, y := ny, vx := vx, vy := vy }

def fnv4 (h : UInt64) (v : UInt32) : UInt64 :=
  let p : UInt64 := 1099511628211
  let h := (h ^^^ (v &&& 255).toUInt64) * p
  let h := (h ^^^ ((v >>> 8) &&& 255).toUInt64) * p
  let h := (h ^^^ ((v >>> 16) &&& 255).toUInt64) * p
  (h ^^^ (v >>> 24).toUInt64) * p

/-- Steps every ball; a slot that holds none yet gets one. -/
def stress (tiles : ByteArray) (rng : UInt32) (es : Array Ent) : UInt32 × Array Ent := Id.run do
  let mut es := es
  let mut r := rng
  for i in [0 : es.size] do
    r := rnd r
    let e := es[i]!
    es := es.set! i (if e.kind == 8 then ball tiles e r else spawnBall r)
  return (r, es)

/-- Each ball's heat decays and takes up its fall speed. -/
def warm (es : Array Ent) (heat : Array Float32) : Array Float32 := Id.run do
  let mut heat := heat
  for i in [0 : min heat.size es.size] do
    heat := heat.set! i (heat[i]! * 0.98 + es[i]!.vy.abs * DT)
  return heat

def total (heat : Array Float32) : Float32 := Id.run do
  let mut t : Float32 := 0.0
  for h in heat do t := t + h
  return t

/-- The stub renderer: FNV-1a of every ball's position, carried over the frames. -/
def render (es : Array Ent) (h : UInt64) : UInt64 := Id.run do
  let mut h := h
  for i in [0 : es.size] do
    let e := es[i]!
    h := fnv4 (fnv4 h e.x.toBits) e.y.toBits
  return h

def main (args : List String) : IO Unit := do
  let (k, steps) := match args.map String.toNat? with
    | [some k, some steps] => (k, steps)
    | _ => (1000, 100)
  let tiles := mkTiles
  let mut es : Array Ent := Array.replicate k { x := 0.0, y := 0.0, vx := 0.0, vy := 0.0, t := 0.0, kind := 0 }
  let mut heat : Array Float32 := Array.replicate k 0.0
  let mut rng : UInt32 := 2463534242
  let mut drawn : UInt64 := 14695981039346656037
  let mut energy : Float32 := 0.0
  for _ in [0:steps] do
    let (r, es') := stress tiles rng es
    rng := r
    es := es'
    heat := warm es heat
    energy := total heat
    drawn := render es drawn
  IO.println s!"{drawn} {energy.toBits}"
