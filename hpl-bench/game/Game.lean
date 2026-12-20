module
public import Leaner.Annot.CLayout

public section

@[unboxed] structure Entity where
  x : Float
  y : Float
  vx : Float
  vy : Float
  hp : UInt32
  kind : UInt8
  deriving Inhabited

inductive Tree where
  | leaf
  | node (l r : Tree) (w : UInt32)

structure World where
  ents : Array Entity
  rng : UInt64
  level : Tree
  epoch : UInt64
  pathAcc : UInt64

def W : Float := 1000.0
def DT : Float := 1.0 / 60.0
def G : Nat := 64
def CELL : Float := W / 64.0
def R2 : Float := 9.0
def TREE_NODES : Nat := 100000

def next (s : UInt64) : UInt64 := s * 6364136223846793005 + 1442695040888963407
def unit (s : UInt64) : Float := (s >>> 11).toFloat / 9007199254740992.0

def spawn (s : UInt64) : Entity × UInt64 :=
  let s1 := next s
  let s2 := next s1
  let s3 := next s2
  let s4 := next s3
  let s5 := next s4
  let k := ((s5 >>> 33) % 4).toUInt8
  ({ x := unit s1 * W, y := unit s2 * W, vx := (unit s3 - 0.5) * 120.0, vy := (unit s4 - 0.5) * 120.0,
     hp := 60 + 20 * k.toUInt32, kind := k }, s5)

def spawnTo (n : Nat) (es : Array Entity) (s : UInt64) : Array Entity × UInt64 := Id.run do
  let mut es := es
  let mut s := s
  while es.size < n do
    let (e, s') := spawn s
    es := es.push e
    s := s'
  return (es, s)

def buildTree (epoch : UInt64) (n : Nat) : Nat → Nat → Tree
  | 0, _ => .leaf
  | d + 1, i =>
    if i ≥ n then .leaf
    else .node (buildTree epoch n d (2 * i + 1)) (buildTree epoch n d (2 * i + 2))
      ((i.toUInt64 * 2654435761 + epoch * 40503) &&& 0xffffffff).toUInt32

def walk : Tree → UInt64 → UInt64 → UInt64
  | .leaf, _, acc => acc
  | .node l r w, bits, acc =>
    if bits &&& 1 == 0 then walk l (bits >>> 1) (acc + w.toUInt64) else walk r (bits >>> 1) (acc + w.toUInt64)

def treeSum : Tree → UInt64
  | .leaf => 0
  | .node l r w => treeSum l + treeSum r + w.toUInt64

def bounce (p v : Float) : Float × Float :=
  let q := p + v * DT
  if q < 0.0 then (-q, -v) else if q >= W then (2.0 * W - q, -v) else (q, v)

def integrate (es : Array Entity) : Array Entity :=
  es.map fun e =>
    let (x, vx) := bounce e.x e.vx
    let (y, vy) := bounce e.y e.vy
    { e with x := x, y := y, vx := vx, vy := vy }

def cellOf (e : Entity) : Nat :=
  min (G - 1) (e.x / CELL).toUInt64.toNat * G + min (G - 1) (e.y / CELL).toUInt64.toNat

def broadPhase (es : Array Entity) : Array UInt32 := Id.run do
  let cells := es.map cellOf
  let mut start := Array.replicate (G * G + 1) 0
  for c in cells do
    start := start.modify (c + 1) (· + 1)
  for i in [0:G * G] do
    let s := start[i]!
    start := start.modify (i + 1) (· + s)
  let mut pos := start
  let mut order := Array.replicate es.size 0
  for i in [0:es.size] do
    let c := cells[i]!
    order := order.set! pos[c]! i
    pos := pos.modify c (· + 1)
  let mut dmg := Array.replicate es.size (0 : UInt32)
  for c in [0:G * G] do
    let hi := start[c + 1]!
    for a in [start[c]!:hi] do
      let ea := es[order[a]!]!
      for b in [a + 1:hi] do
        let eb := es[order[b]!]!
        let dx := ea.x - eb.x
        let dy := ea.y - eb.y
        if dx * dx + dy * dy < R2 then
          dmg := dmg.modify order[a]! (· + 1)
          dmg := dmg.modify order[b]! (· + 1)
  return dmg

def applyDamage (es : Array Entity) (dmg : Array UInt32) : Array Entity :=
  (Array.zipWith (fun e d => { e with hp := if e.hp > d then e.hp - d else 0 }) es dmg).filter (·.hp > 0)

def step (n k : Nat) (f : Nat) (w : World) : World :=
  let ⟨ents, rng, level, epoch, pathAcc⟩ := w
  let es := integrate ents
  let es := applyDamage es (broadPhase es)
  let (es, rng) := spawnTo n es rng
  let pathAcc := pathAcc + walk level (f.toUInt64 * 0x9E3779B97F4A7C15) 0
  if (f + 1) % k == 0 then ⟨es, rng, buildTree (epoch + 1) TREE_NODES 20 0, epoch + 1, pathAcc⟩
  else ⟨es, rng, level, epoch, pathAcc⟩

def mix (h v : UInt64) : UInt64 := (h ^^^ v) * 1099511628211

def checksum (w : World) : UInt64 :=
  let h := w.ents.foldl (fun h e => mix (mix (mix (mix (mix h e.x.toBits) e.y.toBits) e.hp.toUInt64) e.kind.toUInt64) e.vx.toBits) 14695981039346656037
  mix (mix (mix h w.ents.size.toUInt64) (treeSum w.level)) w.pathAcc

def pct (a : Array Nat) (num den : Nat) : Nat := a[((a.size * num + den - 1) / den) - 1]!

def main (args : List String) : IO UInt32 := do
  let json := args.contains "--json"
  let nums := (args.filter (· != "--json")).filterMap String.toNat?
  let n := nums.getD 0 20000
  let frames := nums.getD 1 3000
  let k := nums.getD 2 250
  let (es, rng) := spawnTo n #[] 88172645463325252
  let mut w : World := ⟨es, rng, buildTree 0 TREE_NODES 20 0, 0, 0⟩
  let mut times : Array Nat := Array.mkEmpty frames
  let t00 ← IO.monoNanosNow
  for f in [0:frames] do
    let t0 ← IO.monoNanosNow
    w := step n k f w
    let t1 ← IO.monoNanosNow
    times := times.push (t1 - t0)
  let t01 ← IO.monoNanosNow
  let ck := checksum w
  let sorted := times.qsort (· < ·)
  let ps := [("p50", pct sorted 50 100), ("p90", pct sorted 90 100), ("p99", pct sorted 99 100), ("p999", pct sorted 999 1000), ("max", sorted.back!)]
  let worst := ((List.range frames).toArray.qsort (fun a b => times[a]! > times[b]! || (times[a]! == times[b]! && a < b))).extract 0 5
  if json then
    let psj := ",".intercalate (ps.map fun (m, v) => s!"\"{m}_ns\":{v}")
    let wj := ",".intercalate (worst.toList.map fun f => s!"[{f},{times[f]!}]")
    let tj := if args.contains "--times" then s!",\"times\":[{",".intercalate (times.toList.map toString)}]" else ""
    IO.println s!"\{\"bench\":\"game\",\"lang\":\"lean\",\"n\":{n},\"frames\":{frames},\"k\":{k},\"checksum\":{ck},\"total_ns\":{t01 - t00},{psj},\"worst\":[{wj}]{tj}}"
  else
    IO.println s!"game lean config n={n} frames={frames} k={k}"
    IO.println s!"game lean checksum {ck}"
    IO.println s!"game lean total_ns {t01 - t00}"
    for (m, v) in ps do IO.println s!"game lean {m}_ns {v}"
    let mut r := 1
    for f in worst do
      IO.println s!"game lean worst rank={r} frame={f} ns={times[f]!} rebuild={(f + 1) % k == 0}"
      r := r + 1
  return 0
