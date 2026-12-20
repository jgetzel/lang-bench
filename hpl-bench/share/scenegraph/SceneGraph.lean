def fnv (h v : UInt64) : UInt64 := (h ^^^ v) * 1099511628211
def nxt (s : UInt64) : UInt64 := s * 6364136223846793005 + 1442695040888963407

def loc0 (i : Nat) : UInt64 := (i.toUInt64 * 2654435761) &&& 1023

def runArena (L F : Nat) : UInt64 := Id.run do
  let N := (4 ^ L - 1) / 3
  let mut loc := (Array.range N).map loc0
  let mut wor := Array.replicate N (0 : UInt64)
  let mut s : UInt64 := 7
  let mut acc : UInt64 := 0
  for f in [0:F] do
    for _ in [0:64] do
      s := nxt s
      let id := ((s >>> 33) % N.toUInt64).toNat
      loc := loc.modify id (fun x => (x + f.toUInt64 + 1) &&& 1023)
    wor := wor.set! 0 loc[0]!
    for i in [1:N] do
      wor := wor.set! i (wor[(i - 1) / 4]! + loc[i]!)
    for _ in [0:256] do
      s := nxt s
      let id := ((s >>> 33) % N.toUInt64).toNat
      acc := fnv acc wor[id]!
  return acc

inductive Tree
  | mk (loc : UInt64) (world : UInt64) (kids : Array Tree)

instance : Inhabited Tree := ⟨.mk 0 0 #[]⟩

partial def Tree.build (N i : Nat) : Tree :=
  .mk (loc0 i) 0 (Id.run do
    let mut ks := #[]
    for j in [0:4] do
      if 4 * i + 1 + j < N then ks := ks.push (Tree.build N (4 * i + 1 + j))
    return ks)

partial def pathOf (id : Nat) : List Nat :=
  if id == 0 then [] else pathOf ((id - 1) / 4) ++ [(id - 1) % 4]

partial def Tree.upd : Tree → List Nat → (UInt64 → UInt64) → Tree
  | .mk l w ks, [], f => .mk (f l) w ks
  | .mk l w ks, j :: js, f => .mk l w (ks.modify j (fun k => k.upd js f))

partial def Tree.refresh (pw : UInt64) : Tree → Tree
  | .mk l _ ks => let w := pw + l; .mk l w (ks.map (Tree.refresh w))

partial def Tree.worldAt : Tree → List Nat → UInt64
  | .mk _ w _, [] => w
  | .mk _ _ ks, j :: js => (ks[j]!).worldAt js

def runTree (L F : Nat) : UInt64 := Id.run do
  let N := (4 ^ L - 1) / 3
  let mut t := Tree.build N 0
  let mut s : UInt64 := 7
  let mut acc : UInt64 := 0
  for f in [0:F] do
    for _ in [0:64] do
      s := nxt s
      let id := ((s >>> 33) % N.toUInt64).toNat
      t := t.upd (pathOf id) (fun x => (x + f.toUInt64 + 1) &&& 1023)
    t := t.refresh 0
    for _ in [0:256] do
      s := nxt s
      let id := ((s >>> 33) % N.toUInt64).toNat
      acc := fnv acc (t.worldAt (pathOf id))
  return acc

def main (args : List String) : IO Unit := do
  let [mode, l, f] := args | throw (IO.userError "usage: SceneGraph MODE L F")
  match mode with
  | "arena" => IO.println (runArena l.toNat! f.toNat!)
  | "tree" => IO.println (runTree l.toNat! f.toNat!)
  | _ => throw (IO.userError s!"unknown mode {mode}")
