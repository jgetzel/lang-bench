structure Entity where
  x : Float
  y : Float
  vx : Float
  vy : Float
  hp : UInt32
  kind : UInt8
  mass : UInt32

def W : Float := 1000.0

def bounce (p v : Float) : Float × Float :=
  let q := p + v * (1.0 / 60.0)
  if q < 0.0 then (-q, -v) else if q >= W then (2.0 * W - q, -v) else (q, v)

@[export gp_tick] def tick (es : Array Entity) : Array Entity :=
  es.map fun e =>
    let (x, vx) := bounce e.x e.vx
    let (y, vy) := bounce e.y (e.vy )
    { e with x := x, y := y, vx := vx, vy := vy }

@[export gp_init] def init (n : UInt32) : Array Entity :=
  (Array.range n.toNat).map fun i =>
    { x := i.toFloat, y := (i * 7 % 1000).toFloat, vx := 30.0, vy := 20.0, hp := 100, kind := (i % 4).toUInt8 , mass := 1 }

@[export gp_sum] def sum (es : Array Entity) : Float :=
  es.foldl (fun a e => a + e.x + e.y + e.vy) 0.0

@[export gp_mkfn] def mkfn (k : Float) : Option (Float → Float) := some fun x => x * k * 1.0
