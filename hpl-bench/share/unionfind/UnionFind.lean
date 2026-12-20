def fnv (h v : UInt64) : UInt64 := (h ^^^ v) * 1099511628211
def nxt (s : UInt64) : UInt64 := s * 6364136223846793005 + 1442695040888963407

partial def findI (p : Array Nat) (x : Nat) : Nat × Array Nat :=
  let px := p[x]!
  if px == x then (x, p) else
    let (r, p) := findI p px
    (r, p.set! x r)

partial def rootI (p : Array Nat) (x : Nat) : Nat :=
  let px := p[x]!
  if px == x then x else rootI p px

def runIdx (k E : Nat) : UInt64 := Id.run do
  let V := 1 <<< k
  let mask := (V - 1).toUInt64
  let mut p := Array.range V
  let mut snap : Array Nat := #[]
  let mut s : UInt64 := 99
  let mut cnt := 0
  let mut sum : UInt64 := 0
  for j in [0:E] do
    s := nxt s
    let u := ((s >>> 33) &&& mask).toNat
    s := nxt s
    let v := ((s >>> 33) &&& mask).toNat
    let (ru, p1) := findI p u
    let (rv, p2) := findI p1 v
    p := p2
    if ru != rv then
      p := p.set! ru rv
      cnt := cnt + 1
      sum := sum + j.toUInt64
      if cnt == V / 2 then snap := p
  let mut acc := fnv (fnv 0 sum) cnt.toUInt64
  for _ in [0:V] do
    s := nxt s
    let a := ((s >>> 33) &&& mask).toNat
    s := nxt s
    let b := ((s >>> 33) &&& mask).toNat
    acc := fnv acc (if rootI snap a == rootI snap b then 1 else 0)
    acc := fnv acc (if rootI p a == rootI p b then 1 else 0)
  return acc

inductive PT
  | leaf (v : Nat)
  | node (l r : PT)

instance : Inhabited PT := ⟨.leaf 0⟩

def PT.build : Nat → Nat → PT
  | 0, base => .leaf base
  | d + 1, base => .node (PT.build d base) (PT.build d (base + (1 <<< d)))

def PT.get : PT → Nat → Nat → Nat
  | .leaf v, _, _ => v
  | .node l r, d, i => if d == 0 then 0 else if i.testBit (d - 1) then r.get (d - 1) i else l.get (d - 1) i

def PT.set : PT → Nat → Nat → Nat → PT
  | .leaf _, _, _, v => .leaf v
  | .node l r, d, i, v => if d == 0 then .node l r else if i.testBit (d - 1) then .node l (r.set (d - 1) i v) else .node (l.set (d - 1) i v) r

partial def findP (k : Nat) (p : PT) (x : Nat) : Nat × PT :=
  let px := p.get k x
  if px == x then (x, p) else
    let (r, p) := findP k p px
    (r, p.set k x r)

partial def rootP (k : Nat) (p : PT) (x : Nat) : Nat :=
  let px := p.get k x
  if px == x then x else rootP k p px

def runPtr (k E : Nat) : UInt64 := Id.run do
  let V := 1 <<< k
  let mask := (V - 1).toUInt64
  let mut p := PT.build k 0
  let mut snap : PT := .leaf 0
  let mut s : UInt64 := 99
  let mut cnt := 0
  let mut sum : UInt64 := 0
  for j in [0:E] do
    s := nxt s
    let u := ((s >>> 33) &&& mask).toNat
    s := nxt s
    let v := ((s >>> 33) &&& mask).toNat
    let (ru, p1) := findP k p u
    let (rv, p2) := findP k p1 v
    p := p2
    if ru != rv then
      p := p.set k ru rv
      cnt := cnt + 1
      sum := sum + j.toUInt64
      if cnt == V / 2 then snap := p
  let mut acc := fnv (fnv 0 sum) cnt.toUInt64
  for _ in [0:V] do
    s := nxt s
    let a := ((s >>> 33) &&& mask).toNat
    s := nxt s
    let b := ((s >>> 33) &&& mask).toNat
    acc := fnv acc (if rootP k snap a == rootP k snap b then 1 else 0)
    acc := fnv acc (if rootP k p a == rootP k p b then 1 else 0)
  return acc

def main (args : List String) : IO Unit := do
  let [mode, k, e] := args | throw (IO.userError "usage: UnionFind MODE K E")
  match mode with
  | "idx" => IO.println (runIdx k.toNat! e.toNat!)
  | "ptr" => IO.println (runPtr k.toNat! e.toNat!)
  | _ => throw (IO.userError s!"unknown mode {mode}")
