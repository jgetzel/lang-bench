@[noinline] def leaf (i : Nat) : Nat := (i * 7 + 3) % 1000

@[noinline] def spawns (k : Nat) : Nat :=
  let ts := (List.range k).map fun i => Task.spawn fun _ => leaf i
  ts.foldl (fun s t => s + t.get) 0

@[noinline] def chain (k : Nat) : Nat :=
  let t := (List.range k).foldl (fun t i => t.map (· + leaf i)) (Task.spawn fun _ => 1)
  t.get

@[noinline] def ioTasks (k : Nat) : IO Nat := do
  let ts ← (List.range k).mapM fun i => IO.asTask (pure (leaf i))
  let mut s := 0
  for t in ts do
    match ← IO.wait t with
    | .ok v => s := s + v
    | .error _ => pure ()
  return s

@[noinline] def refs (n : Nat) : IO Nat := do
  let r ← IO.mkRef 0
  for i in [0:n] do r.modify (· + leaf i)
  r.get

@[noinline] def thunks (n : Nat) : Nat :=
  (List.range n).foldl (fun s i => s + (Thunk.mk fun _ => leaf i).get) 0

def main (args : List String) : IO Unit := do
  let k := (args.headD "20000").toNat!
  match args.drop 1 with
  | ["spawns"] => IO.println s!"{spawns k}"
  | ["chain"] => IO.println s!"{chain k}"
  | ["io"] => IO.println s!"{← ioTasks k}"
  | ["refs"] => IO.println s!"{← refs (k * 50)}"
  | ["thunks"] => IO.println s!"{thunks (k * 5)}"
  | _ => IO.println s!"{spawns k} {chain k} {← ioTasks k} {← refs (k * 50)} {thunks (k * 5)}"
