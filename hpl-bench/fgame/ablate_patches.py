P = {}
P['systems'] = ('`systems.foldl (fun w sys => sys w) w` -> the five systems called directly', [
  ('  modify fun w => systems.foldl (fun w sys => sys w) w\n',
   '  modify fun w => render (stats (warm (stress (particles w))))\n'),
])
P['loadmap'] = ('load: `tiles := cells.map fun i => {..}` (Array Nat -> Array Ent) -> a fold that writes w.tiles in place', [
  ('    tiles := cells.map fun i => { x := x i, y := y i, vx := 0.0, vy := 0.0, t := 0.0, kind := kindOf (ch i) }\n',
   '    tiles := cells.foldl (fun ts i => ts.set! i { x := x i, y := y i, vx := 0.0, vy := 0.0, t := 0.0, kind := kindOf (ch i) }) w.tiles\n'),
])
P['mapcapture'] = ('enemies: `w.enemies.map (patrol w.tiles)` -> a List.range fold with set!', [
  ('  let w := { w with enemies := w.enemies.map (patrol w.tiles) }\n',
   '  let w := (List.range w.enemies.size).foldl (fun w i => { w with enemies := w.enemies.set! i (patrol w.tiles w.enemies[i]!) }) w\n'),
])
P['mapm'] = ('stress: `w.balls.mapM` in StateM UInt32 -> a for loop with set! (not with `foldpush`)', [
  ('def stress (w : World) : World :=\n  let (balls, rng) := (w.balls.mapM (m := StateM UInt32) fun e => do\n    let r ← roll\n    return if e.kind == 8 then ball w.tiles e r else spawnBall r).run w.s.rng\n  { w with balls := balls, s := { w.s with rng := rng } }\n\n',
   'def stress (w : World) : World := Id.run do\n  let mut w := w\n  let mut r := w.s.rng\n  for i in [0:w.balls.size] do\n    r := rnd r\n    let e := w.balls[i]!\n    w := { w with balls := w.balls.set! i (if e.kind == 8 then ball w.tiles e r else spawnBall r) }\n  return { w with s := { w.s with rng := r } }\n\n'),
])
P['filtersize'] = ('stats: `(w.parts.filter p).size` -> a counting foldl', [
  ('live := (w.parts.filter (·.kind != 0)).size',
   'live := w.parts.foldl (fun n e => if e.kind != 0 then n + 1 else n) 0'),
])
P['zipwith'] = ('warm: `Array.zipWith f w.heat w.balls` -> a for loop with set!', [
  ('def warm (w : World) : World :=\n  { w with heat := Array.zipWith (fun h e => h * 0.98 + e.vy.abs * DT) w.heat w.balls }\n\n',
   'def warm (w : World) : World := Id.run do\n  let mut w := w\n  for i in [0:w.heat.size] do\n    w := { w with heat := w.heat.set! i (w.heat[i]! * 0.98 + w.balls[i]!.vy.abs * DT) }\n  return w\n\n'),
])
P['checksumlist'] = ('checksum: a List of the four arrays folded -> four folds', [
  ('  [w.tiles, w.enemies, w.parts, w.balls].foldl (fun h es => es.foldl (fun h e =>\n    fnv4 (fnv4 (fnv4 (fnv4 (fnv4 (fnv4 h e.x.toBits) e.y.toBits) e.vx.toBits) e.vy.toBits) e.t.toBits) e.kind) h) 14695981039346656037\n',
   '  let f (h : UInt64) (es : Array Ent) : UInt64 := es.foldl (fun h e =>\n    fnv4 (fnv4 (fnv4 (fnv4 (fnv4 (fnv4 h e.x.toBits) e.y.toBits) e.vx.toBits) e.vy.toBits) e.t.toBits) e.kind) h\n  f (f (f (f 14695981039346656037 w.tiles) w.enemies) w.parts) w.balls\n'),
])
P['option'] = ('tileAt, tk: `(tiles[i]?.map (·.kind)).getD 0` -> a range test and `tiles[i]!.kind`', [
  ('  else if y < 0.0 then 0\n  else (tiles[tileIx x y]?.map (·.kind)).getD 0\n',
   '  else if y < 0.0 || y >= LH.toFloat32 * T then 0\n  else tiles[tileIx x y]!.kind\n'),
  ('else if r < 0 then 0 else (tiles[(r * 80 + c).toNatClampNeg]?.map (·.kind)).getD 0',
   'else if r < 0 || r >= 18 then 0 else tiles[(r * 80 + c).toNatClampNeg]!.kind'),
])
P['statem'] = ('frame: StateM World (get, modify) -> a World -> World function (includes `systems`)', [
  ('def frame : StateM World Unit := do\n  modify think\n  let s0 := (← get).s\n  modify rules\n  let s := (← get).s\n  let cx := s.px + PW * 0.5\n  let cy := s.py + PH * 0.5\n  if s.coins > s0.coins then modify (burst · 8 cx cy 260.0 260.0 0.6 7)\n  if s.deaths > s0.deaths then modify (burst · 24 cx cy 500.0 500.0 0.8 9)\n  modify fun w => systems.foldl (fun w sys => sys w) w\n  modify fun w => { w with s := { w.s with shake := w.s.shake * 0.93, tick := w.s.tick + 1 } }\n\n',
   'def frame (w : World) : World :=\n  let w := think w\n  let s0 := w.s\n  let w := rules w\n  let s := w.s\n  let cx := s.px + PW * 0.5\n  let cy := s.py + PH * 0.5\n  let w := if s.coins > s0.coins then burst w 8 cx cy 260.0 260.0 0.6 7 else w\n  let w := if s.deaths > s0.deaths then burst w 24 cx cy 500.0 500.0 0.8 9 else w\n  let w := render (stats (warm (stress (particles w))))\n  { w with s := { w.s with shake := w.s.shake * 0.93, tick := w.s.tick + 1 } }\n\n'),
  ('  let w := (frame.run h.w).2\n',
   '  let w := frame h.w\n'),
])
P['loop'] = ('main: `while` in IO over Host with `step : Host -> IO Host` -> a `for` in IO with `let mut w`', [
  ('structure Host where\n  w : World\n  sum : UInt64 := 0\n  worst : UInt64 := 0\n\ndef step (h : Host) : IO Host := do\n  let t0 ← now\n  let w := (frame.run h.w).2\n  let t := (← now) - t0\n  return { h with w := w, sum := h.sum + t, worst := max h.worst t }\n\ndef main (args : List String) : IO UInt32 := do\n  let k := args[0]!.toNat!\n  let steps := args[1]!.toNat!\n  let mut h : Host := { w := resize { tiles := Array.replicate (LW * LH) ent0, enemies := Array.replicate NE ent0 } k }\n  let _ ← now\n  while h.w.s.tick.toNat < steps do\n    h ← step h\n  let w := h.w\n  let s := w.s\n  IO.println s!"fgame balls {k}\\nfgame steps {steps}\\nfgame checksum {checksum w}\\nfgame drawn {w.drawn}\\nfgame live {w.live}\\nfgame energy_bits {w.energy.toBits}\\nfgame level {s.level}\\nfgame coins {s.coins}\\nfgame deaths {s.deaths}\\nfgame px_bits {s.px.toBits}\\nfgame rng {s.rng}"\n  IO.println s!"fgame time step_ns_avg={h.sum.toNat / max steps 1} step_ns_worst={h.worst}"\n  return 0\n\n',
   'def main (args : List String) : IO UInt32 := do\n  let k := args[0]!.toNat!\n  let steps := args[1]!.toNat!\n  let mut w : World := resize { tiles := Array.replicate (LW * LH) ent0, enemies := Array.replicate NE ent0 } k\n  let mut sum : UInt64 := 0\n  let mut worst : UInt64 := 0\n  let _ ← now\n  for _ in [0:steps] do\n    let t0 ← now\n    w := FRAMECALL\n    let t := (← now) - t0\n    sum := sum + t\n    worst := max worst t\n  let s := w.s\n  IO.println s!"fgame balls {k}\\nfgame steps {steps}\\nfgame checksum {checksum w}\\nfgame drawn {w.drawn}\\nfgame live {w.live}\\nfgame energy_bits {w.energy.toBits}\\nfgame level {s.level}\\nfgame coins {s.coins}\\nfgame deaths {s.deaths}\\nfgame px_bits {s.px.toBits}\\nfgame rng {s.rng}"\n  IO.println s!"fgame time step_ns_avg={sum.toNat / max steps 1} step_ns_worst={worst}"\n  return 0\n\n'),
])
P['listrange'] = ('burst, enemies: `(List.range n).foldl` over the World -> `for` loops in Id.run (not with `mapcapture`)', [
  ('def burst (w : World) (n : Nat) (x y spd up life : Float32) (kind : UInt32) : World :=\n  (List.range n).foldl (fun w _ =>\n    let r1 := rnd w.s.rng\n    let r := rnd r1\n    { w with\n      parts := w.parts.set! (w.s.pnext.toNat % NP)\n        { x := x, y := y, vx := (unit r1 - 0.5) * spd, vy := -(unit r) * up, t := life * (0.5 + 0.5 * unit r1), kind := kind }\n      s := { w.s with rng := r, pnext := w.s.pnext + 1 } }) w\n\n',
   'def burst (w : World) (n : Nat) (x y spd up life : Float32) (kind : UInt32) : World := Id.run do\n  let mut w := w\n  for _ in [0:n] do\n    let r1 := rnd w.s.rng\n    let r := rnd r1\n    w := { w with\n      parts := w.parts.set! (w.s.pnext.toNat % NP)\n        { x := x, y := y, vx := (unit r1 - 0.5) * spd, vy := -(unit r) * up, t := life * (0.5 + 0.5 * unit r1), kind := kind }\n      s := { w.s with rng := r, pnext := w.s.pnext + 1 } }\n  return w\n\n'),
  ('def enemies (w : World) : World :=\n  let w := { w with enemies := w.enemies.map (patrol w.tiles) }\n  (List.range w.enemies.size).foldl (fun w i =>\n    let e := w.enemies[i]!\n    match contact w.s e with\n    | some true =>\n      burst { w with enemies := w.enemies.set! i { e with kind := 0 }, s := { w.s with vy := -400.0, shake := 6.0 } }\n        12 (e.x + 14.0) (e.y + 14.0) 400.0 300.0 0.6 9\n    | some false => if w.s.mode == 1 then { w with s := die w.s } else w\n    | none => w) w\n\n',
   'def enemies (w : World) : World := Id.run do\n  let mut w := { w with enemies := w.enemies.map (patrol w.tiles) }\n  for i in [0:w.enemies.size] do\n    let e := w.enemies[i]!\n    match contact w.s e with\n    | some true =>\n      w := burst { w with enemies := w.enemies.set! i { e with kind := 0 }, s := { w.s with vy := -400.0, shake := 6.0 } }\n        12 (e.x + 14.0) (e.y + 14.0) 400.0 300.0 0.6 9\n    | some false => if w.s.mode == 1 then w := { w with s := die w.s }\n    | none => pure ()\n  return w\n\n'),
])
P['shrink'] = ('resize: `shrink .. ++ Array.replicate ..` -> `Array.replicate`', [
  ('def resize (w : World) (k : Nat) : World :=\n  { w with\n    balls := w.balls.shrink k ++ Array.replicate (k - w.balls.size) ent0\n    heat := w.heat.shrink k ++ Array.replicate (k - w.heat.size) 0.0 }\n\n',
   'def resize (w : World) (k : Nat) : World :=\n  { w with balls := Array.replicate k ent0, heat := Array.replicate k 0.0 }\n\n'),
])
P['find'] = ('think: `(w.enemies.find? p).isSome` -> `w.enemies.any p`', [
  ('    let near := w.enemies.find? fun e => e.kind == 5 && e.x > s.px && e.x - s.px < 80.0 && (e.y - s.py).abs < 48.0\n',
   '    let near := w.enemies.any fun e => e.kind == 5 && e.x > s.px && e.x - s.px < 80.0 && (e.y - s.py).abs < 48.0\n'),
  ('      || near.isSome\n',
   '      || near\n'),
])
P['loadfoes'] = ('load: `filterMap .. |>.extract 0 NE` and `++ Array.replicate` -> a fold that writes the slots', [
  ("  let foes := (cells.filterMap fun i =>\n    if ch i == 'E'.toUInt8 then some { x := x i + 2.0, y := y i + 4.0, vx := -60.0, vy := 0.0, t := 0.0, kind := 5 : Ent } else none).extract 0 NE\n",
   "  let foes := (cells.foldl (fun (es, n) i =>\n    if ch i == 'E'.toUInt8 && n < NE then (es.set! n { x := x i + 2.0, y := y i + 4.0, vx := -60.0, vy := 0.0, t := 0.0, kind := 5 : Ent }, n + 1) else (es, n)) (Array.replicate NE ent0, 0)).1\n"),
  ('    enemies := foes ++ Array.replicate (NE - foes.size) ent0\n',
   '    enemies := foes\n'),
])
P['foldpush'] = ('stress: `w.balls.mapM` in StateM UInt32 -> a foldl over (out.push .., rng) (not with `mapm`)', [
  ('  let (balls, rng) := (w.balls.mapM (m := StateM UInt32) fun e => do\n    let r ← roll\n    return if e.kind == 8 then ball w.tiles e r else spawnBall r).run w.s.rng\n',
   '  let (balls, rng) := w.balls.foldl (fun (out, r) e =>\n    let r := rnd r\n    (out.push (if e.kind == 8 then ball w.tiles e r else spawnBall r), r)) (Array.mkEmpty w.balls.size, w.s.rng)\n'),
])
P['partmap'] = ('particles: `w.parts.map f` -> a for loop with set!', [
  ('def particles (w : World) : World :=\n  { w with parts := w.parts.map fun e =>\n      if e.kind == 0 then e else\n      let t := e.t - DT\n      if t <= 0.0 then { e with kind := 0 }\n      else { e with x := e.x + e.vx * DT, y := e.y + e.vy * DT, vy := e.vy + 500.0 * DT, t := t } }\n\n',
   'def particles (w : World) : World := Id.run do\n  let mut w := w\n  for i in [0:w.parts.size] do\n    let e := w.parts[i]!\n    if e.kind != 0 then\n      let t := e.t - DT\n      w := { w with parts := w.parts.set! i (if t <= 0.0 then { e with kind := 0 }\n        else { e with x := e.x + e.vx * DT, y := e.y + e.vy * DT, vy := e.vy + 500.0 * DT, t := t }) }\n  return w\n\n'),
])
