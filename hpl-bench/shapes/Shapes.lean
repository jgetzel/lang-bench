import Std.Data.HashMap

structure V where
  x : Float32
  y : Float32
  deriving Inhabited

def dt : Float32 := 1.0 / 120.0

inductive Kind where
  | player
  | enemy (hp : UInt32) (target : UInt32)
  | bullet (ttl : Float32)
  | pickup (item : UInt8)
  deriving Inhabited

structure E1 where
  x : Float32
  y : Float32
  vx : Float32
  vy : Float32
  kind : Kind
  deriving Inhabited

def mk1 (i : Nat) : E1 :=
  let f := i.toFloat32
  { x := f, y := f * 0.5, vx := 1.0, vy := -1.0,
    kind := match i % 4 with | 0 => .player | 1 => .enemy 50 i.toUInt32 | 2 => .bullet 0.5 | _ => .pickup 3 }

def stepE1 (e : E1) : E1 :=
  let e := { e with x := e.x + e.vx * dt, y := e.y + e.vy * dt }
  match e.kind with
  | .player => e
  | .enemy hp t => { e with kind := .enemy (if hp > 0 then hp - 1 else 100) t }
  | .bullet ttl => if ttl <= 0.0 then { e with kind := .pickup 1 } else { e with kind := .bullet (ttl - dt) }
  | .pickup i => { e with kind := if i > 200 then .bullet 1.0 else .pickup (i + 1) }

structure E2 where
  x : Float32
  y : Float32
  target : Option UInt32
  deriving Inhabited

def stepE2 (es : Array E2) (e : E2) : E2 :=
  match e.target with
  | none => e
  | some t => match es[t.toNat]? with
    | none => { e with target := none }
    | some o => { e with x := e.x + (o.x - e.x) * dt, y := e.y + (o.y - e.y) * dt }

structure E3 where
  x : Float32
  name : String
  deriving Inhabited

inductive Node where
  | mk (pos : V) (kids : Array Node)
  deriving Inhabited

partial def mkTree (depth : Nat) (fan : Nat) : Node :=
  .mk { x := depth.toFloat32, y := 0.0 } (if depth == 0 then #[] else (Array.range fan).map fun _ => mkTree (depth - 1) fan)

partial def moveT (d : Float32) : Node → Node
  | .mk p ks => .mk { p with x := p.x + d } (ks.map (moveT d))

partial def sumT : Node → Float32
  | .mk p ks => ks.foldl (fun a k => a + sumT k) p.x

def regrid (g : Array (Array UInt32)) (ps : Array V) : Array (Array UInt32) := Id.run do
  let mut g := g.map (·.shrink 0)
  for h : i in [0:ps.size] do
    g := g.modify (ps[i].x.toUInt32.toNat % g.size) (·.push i.toUInt32)
  return g

def run_flat (n steps : Nat) : IO Float32 := do
  let mut s := (Array.range n).map fun i => ({ x := i.toFloat32, y := 1.0 } : V)
  let _ ← IO.monoNanosNow
  for _ in [0:steps] do
    let _ ← IO.monoNanosNow
    s := s.map fun p => { p with x := p.x + dt }
    let _ ← IO.monoNanosNow
  return s.foldl (· + ·.x) 0.0

def run_sum (n steps : Nat) : IO Float32 := do
  let mut s := (Array.range n).map mk1
  let _ ← IO.monoNanosNow
  for _ in [0:steps] do
    let _ ← IO.monoNanosNow
    s := s.map stepE1
    let _ ← IO.monoNanosNow
  return s.foldl (· + ·.x) 0.0

def run_option (n steps : Nat) : IO Float32 := do
  let mut s := (Array.range n).map fun i => ({ x := i.toFloat32, y := 0.0, target := if i % 3 == 0 then none else some (i / 2).toUInt32 } : E2)
  let _ ← IO.monoNanosNow
  for _ in [0:steps] do
    let _ ← IO.monoNanosNow
    s := s.map (stepE2 s)
    let _ ← IO.monoNanosNow
  return s.foldl (· + ·.x) 0.0

def run_tuple (n steps : Nat) : IO Float32 := do
  let mut s := (Array.range n).map fun i => (i.toFloat32, (1.0 : Float32))
  let _ ← IO.monoNanosNow
  for _ in [0:steps] do
    let _ ← IO.monoNanosNow
    s := s.map fun (x, y) => (x + dt, y - dt)
    let _ ← IO.monoNanosNow
  return s.foldl (· + ·.1) 0.0

def run_string (n steps : Nat) : IO Float32 := do
  let mut s := (Array.range n).map fun i => ({ x := i.toFloat32, name := s!"e{i}" } : E3)
  let _ ← IO.monoNanosNow
  for _ in [0:steps] do
    let _ ← IO.monoNanosNow
    s := s.map fun e => { e with x := e.x + dt }
    let _ ← IO.monoNanosNow
  return s.foldl (· + ·.x) 0.0

def run_list (n steps : Nat) : IO Float32 := do
  let mut s := (List.range n).map fun i => ({ x := i.toFloat32, y := 1.0 } : V)
  let _ ← IO.monoNanosNow
  for _ in [0:steps] do
    let _ ← IO.monoNanosNow
    s := s.map fun p => { p with x := p.x + dt }
    let _ ← IO.monoNanosNow
  return s.foldl (· + ·.x) 0.0

def run_tree (n steps : Nat) : IO Float32 := do
  let mut s := mkTree 6 n
  let _ ← IO.monoNanosNow
  for _ in [0:steps] do
    let _ ← IO.monoNanosNow
    s := moveT dt s
    let _ ← IO.monoNanosNow
  return sumT s

def run_grid (n steps : Nat) : IO Float32 := do
  let ps := (Array.range n).map fun i => ({ x := i.toFloat32, y := 1.0 } : V)
  let mut s := Array.replicate 256 (#[] : Array UInt32)
  let _ ← IO.monoNanosNow
  for _ in [0:steps] do
    let _ ← IO.monoNanosNow
    s := regrid s ps
    let _ ← IO.monoNanosNow
  return s.foldl (fun a b => a + b.size.toFloat32) 0.0

def run_hashmap (n steps : Nat) : IO Float32 := do
  let mut s := ((Array.range n).foldl (fun m i => m.insert i.toUInt32 { x := i.toFloat32, y := 1.0 }) ({} : Std.HashMap UInt32 V))
  let _ ← IO.monoNanosNow
  for _ in [0:steps] do
    let _ ← IO.monoNanosNow
    s := (List.range n).foldl (fun m i => m.modify i.toUInt32 fun v => { v with x := v.x + dt }) s
    let _ ← IO.monoNanosNow
  return (List.range n).foldl (fun a i => a + (s[i.toUInt32]?.map (·.x)).getD 0.0) 0.0

def timed (steps : Nat) (s : σ) (f : σ → σ) : IO σ := do
  let _ ← IO.monoNanosNow
  let mut s := s
  for _ in [0:steps] do
    let _ ← IO.monoNanosNow
    s := f s
    let _ ← IO.monoNanosNow
  return s

def run_hof (n steps : Nat) : IO Float32 := do
  let s ← timed steps ((Array.range n).map fun i => ({ x := i.toFloat32, y := 1.0 } : V)) (·.map fun p => { p with x := p.x + dt })
  return s.foldl (· + ·.x) 0.0

-- BEGIN task (research/49-shapes.sh builds the file with and without this block)
def run_task (n steps : Nat) : IO Float32 := do
  let mut s := (Array.range n).map fun i => ({ x := i.toFloat32, y := 1.0 } : V)
  let mut acc : Float32 := 0.0
  let _ ← IO.monoNanosNow
  for _ in [0:steps] do
    let _ ← IO.monoNanosNow
    let old := s
    let t := Task.spawn fun _ => old.foldl (· + ·.y) 0.0
    s := s.map fun p => { p with x := p.x + dt }
    acc := acc + t.get
    let _ ← IO.monoNanosNow
  return acc + s.foldl (· + ·.x) 0.0
-- END task

def main (args : List String) : IO UInt32 := do
  let mode := args[0]!
  let n := args[1]!.toNat!
  let steps := args[2]!.toNat!
  let r ← match mode with
    | "flat" => run_flat n steps
    | "sum" => run_sum n steps
    | "option" => run_option n steps
    | "tuple" => run_tuple n steps
    | "string" => run_string n steps
    | "list" => run_list n steps
    | "tree" => run_tree n steps
    | "grid" => run_grid n steps
    | "hashmap" => run_hashmap n steps
    | "hof" => run_hof n steps
    | "task" => run_task n steps  -- TASK
    | _ => pure 0.0
  IO.println s!"shapes {mode} n={n} steps={steps} sum={r}"
  return 0
