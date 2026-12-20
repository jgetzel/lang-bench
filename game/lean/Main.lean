/-! Entity simulation ("bunnymark" without drawing), natural style: the ball step, `warm`, `stats` and `render` of
high-perf-lean's bench/fgame/Natural.lean on a generated tile map (rules: ../c/main.c). The state is a `World` structure rebuilt
with `{ w with .. }`; systems are `World → World` functions folded from a `List`; the balls go through `mapM` in `StateM`
(the random numbers), `zipWith` and `foldl`; the tile lookup returns an `Option`. Nothing is shaped for a compiler. -/

/-- `kind`: 0 empty slot, 8 ball. `t`: a colour, kept over a respawn. -/
structure Ent where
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
  else if y < 0.0 then false
  else tiles[tileIx x y]?.getD 0 == 1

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

/-- `heat`: one entry per ball. `energy`: the heat of all balls. `drawn`: the stub renderer's hash. -/
structure World where
  tiles : ByteArray := mkTiles
  balls : Array Ent
  heat : Array Float32
  rng : UInt32 := 2463534242
  energy : Float32 := 0.0
  drawn : UInt64 := 14695981039346656037

/-- The next random number. -/
def roll : StateM UInt32 UInt32 := modifyGet fun r => let r := rnd r; (r, r)

/-- Steps every ball; a slot that holds none yet gets one. -/
def stress (w : World) : World :=
  let (balls, rng) := (w.balls.mapM (m := StateM UInt32) fun e => do
    let r ← roll
    return if e.kind == 8 then ball w.tiles e r else spawnBall r).run w.rng
  { w with balls := balls, rng := rng }

/-- Each ball's heat decays and takes up its fall speed. -/
def warm (w : World) : World :=
  { w with heat := Array.zipWith (fun h e => h * 0.98 + e.vy.abs * DT) w.heat w.balls }

def stats (w : World) : World :=
  { w with energy := w.heat.foldl (· + ·) 0.0 }

/-- The stub renderer: FNV-1a of every ball's position, carried over the frames. -/
def render (w : World) : World :=
  { w with drawn := w.balls.foldl (fun h e => fnv4 (fnv4 h e.x.toBits) e.y.toBits) w.drawn }

def systems : List (World → World) := [stress, warm, stats, render]

/-- One 1/120 s step. -/
def frame (w : World) : World := systems.foldl (fun w sys => sys w) w

def main (args : List String) : IO Unit := do
  let (k, steps) := match args.map String.toNat? with
    | [some k, some steps] => (k, steps)
    | _ => (1000, 100)
  let mut w : World := { balls := Array.replicate k { x := 0.0, y := 0.0, vx := 0.0, vy := 0.0, t := 0.0, kind := 0 }, heat := Array.replicate k 0.0 }
  for _ in [0:steps] do
    w := frame w
  IO.println s!"{w.drawn} {w.energy.toBits}"
