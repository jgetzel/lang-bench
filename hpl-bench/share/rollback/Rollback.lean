structure Ent where
  x : UInt64
  y : UInt64
  vx : UInt64
  vy : UInt64

def nxt (s : UInt64) : UInt64 := s * 6364136223846793005 + 1442695040888963407
def fnv (h v : UInt64) : UInt64 := (h ^^^ v) * 1099511628211

def stepEnt (f : UInt64) (e : Ent) : Ent :=
  let vx := (e.vx * 5 + e.x + f) &&& 63
  let vy := (e.vy * 3 + e.y + f * 7) &&& 63
  { x := (e.x + vx) &&& 1023, y := (e.y + vy) &&& 1023, vx := vx, vy := vy }

def step (f : UInt64) (w : Array Ent) : Array Ent := w.map (stepEnt f)

def hashW (w : Array Ent) : UInt64 :=
  w.foldl (fun h e => fnv (fnv (fnv (fnv h e.x) e.y) e.vx) e.vy) 14695981039346656037

def initW (n : Nat) : Array Ent := Id.run do
  let mut s : UInt64 := 12345
  let mut w := Array.mkEmpty n
  for _ in [0:n] do
    s := nxt s
    let x := (s >>> 33) &&& 1023
    s := nxt s
    let y := (s >>> 33) &&& 1023
    s := nxt s
    let vx := (s >>> 33) &&& 63
    s := nxt s
    let vy := (s >>> 33) &&& 63
    w := w.push { x := x, y := y, vx := vx, vy := vy }
  return w

def runLoop (n F : Nat) : UInt64 := Id.run do
  let mut w := initW n
  let mut hist := Array.replicate 8 w
  let mut acc : UInt64 := 0
  for f in [0:F] do
    w := step f.toUInt64 w
    hist := hist.set! (f % 8) w
    if f % 16 == 15 then
      let mut r := hist[(f + 1) % 8]!
      for g in [f - 6:f + 1] do
        r := step g.toUInt64 r
      acc := fnv acc (hashW r)
  return fnv acc (hashW w)

def resim (f : Nat) (hist : Array (Array Ent)) : Array Ent :=
  (List.range' (f - 6) 7).foldl (fun r g => step g.toUInt64 r) hist[(f + 1) % 8]!

def goFn (F : Nat) (f : Nat) (w : Array Ent) (hist : Array (Array Ent)) (acc : UInt64) : UInt64 :=
  if h : f < F then
    let w := step f.toUInt64 w
    let hist := hist.set! (f % 8) w
    let acc := if f % 16 == 15 then fnv acc (hashW (resim f hist)) else acc
    goFn F (f + 1) w hist acc
  else fnv acc (hashW w)
termination_by F - f

def runFn (n F : Nat) : UInt64 :=
  let w := initW n
  goFn F 0 w (Array.replicate 8 w) 0

def main (args : List String) : IO Unit := do
  let [mode, n, f] := args | throw (IO.userError "usage: Rollback MODE N F")
  let (n, f) := (n.toNat!, f.toNat!)
  match mode with
  | "loop" => IO.println (runLoop n f)
  | "fn" => IO.println (runFn n f)
  | _ => throw (IO.userError s!"unknown mode {mode}")
