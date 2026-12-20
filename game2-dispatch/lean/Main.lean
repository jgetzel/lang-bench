/-! game2: what a real game adds to ../../game (same ball step, same four systems), one feature at a time, chosen by the third
argument (rules: ../spec.md). Natural style as in game/lean: a World structure rebuilt with { w with .. }, systems are World → World
functions folded from a List, the balls go through mapM in StateM. Nothing is shaped for a compiler. -/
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

def unit (r : UInt32) : Float32 := (r >>> 8).toFloat32 / 16777216.0

def solidTile (c r : Nat) : Bool := (r >= 16 && c % 20 < 17) || (r == 11 && c % 16 < 5) || (r >= 13 && c % 32 == 30)

def mkTiles : ByteArray := ByteArray.mk ((Array.range (LW * LH)).map fun i => if solidTile (i % LW) (i / LW) then 1 else 0)

def tileIx (x y : Float32) : Nat := (y / T).toUInt32.toNat * LW + (x / T).toUInt32.toNat

def solid (tiles : ByteArray) (x y : Float32) : Bool :=
  if x < 0.0 || x >= LW.toFloat32 * T then true
  else if y < 0.0 then false
  else tiles[tileIx x y]?.getD 0 == 1

def tileLeft (v : Float32) : Float32 := (v / T).floor * T

def spawnBall (r : UInt32) : Ent :=
  let r1 := rnd r
  let r2 := rnd r1
  { x := unit r * (LW.toFloat32 * T - BS), y := unit r1 * 160.0, vx := (unit r2 - 0.5) * 240.0, vy := 0.0, t := unit (rnd r2), kind := 8 }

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

/-- `extra`: the feature's checksum; `bots`: what the behaviours update. -/
structure World where
  tiles : ByteArray := mkTiles
  balls : Array Ent
  heat : Array Float32
  rng : UInt32 := 2463534242
  energy : Float32 := 0.0
  drawn : UInt64 := 14695981039346656037
  rng2 : UInt32 := 88172645
  extra : UInt64 := 0
  bots : Array Ent := #[]

def roll : StateM UInt32 UInt32 := modifyGet fun r => let r := rnd r; (r, r)

def stress (w : World) : World :=
  let (balls, rng) := (w.balls.mapM (m := StateM UInt32) fun e => do
    let r ← roll
    return if e.kind == 8 then ball w.tiles e r else spawnBall r).run w.rng
  { w with balls := balls, rng := rng }

def warm (w : World) : World :=
  { w with heat := Array.zipWith (fun h e => h * 0.98 + e.vy.abs * DT) w.heat w.balls }

def stats (w : World) : World :=
  { w with energy := w.heat.foldl (· + ·) 0.0 }

def render (w : World) : World :=
  { w with drawn := w.balls.foldl (fun h e => fnv4 (fnv4 h e.x.toBits) e.y.toBits) w.drawn }

def spawnMany (n : Nat) (r : UInt32) : Array Ent × UInt32 :=
  ((Array.range n).mapM (m := StateM UInt32) fun _ => do let r ← roll; return spawnBall r).run r

/-! dispatch: the systems and the bots' behaviours are picked at run time from the arguments. -/

def behaviours (c : Float32) : Array (Ent → Ent) := #[
  fun e => let x := e.x + e.vx * DT * c; { e with x := if x >= 2560.0 then x - 2560.0 else if x < 0.0 then x + 2560.0 else x },
  fun e => let vy := e.vy + 9.75 * DT; let y := e.y + vy * DT; if y > 576.0 then { e with y := 0.0, vy := 0.0 } else { e with y := y, vy := vy },
  fun e => let vx := e.vx - e.vy * c * DT; { e with vx := vx, vy := e.vy + e.vx * c * DT, x := e.x + vx * DT },
  fun e => e]

def behave (bs : Array (Ent → Ent)) (w : World) : World :=
  let bots := w.bots.map fun e => bs[e.kind.toNat]! e
  { w with bots := bots, extra := w.extra + bots.foldl (fun s e => s + e.x.toBits.toUInt64) 0 }

def sysByName (bs : Array (Ent → Ent)) : String → Option (World → World)
  | "stress" => some stress | "warm" => some warm | "stats" => some stats | "render" => some render | "behave" => some (behave bs)
  | _ => none

def main (args : List String) : IO UInt32 := do
  let k := (args[0]? >>= String.toNat?).getD 1000
  let steps := (args[1]? >>= String.toNat?).getD 100
  let c := ((args[4]? >>= String.toNat?).getD 4).toFloat32
  let bs := behaviours c
  let (es, r) := spawnMany (4 * k) 88172645
  let mut w : World := { balls := Array.replicate k { x := 0.0, y := 0.0, vx := 0.0, vy := 0.0, t := 0.0, kind := 0 }, heat := Array.replicate k 0.0,
                         bots := es.mapIdx fun i e => { e with kind := (i % 4).toUInt32 }, rng2 := r }
  let some systems := ((args[3]?.getD "stress,warm,stats,render,behave").splitOn ",").mapM (sysByName bs) | IO.eprintln "unknown system"; return 2
  for _ in [0:steps] do
    w := systems.foldl (fun w sys => sys w) w
  IO.println s!"{w.drawn} {w.energy.toBits} {w.extra}"
  return 0
