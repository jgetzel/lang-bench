def puzzles : Array String := #["530070000600195000098000060800060003400803001700020006060000280000419005000080079", "800000000003600000070090200050007000000045700000100030001000068008500010090000400"]
def mults : Array Nat := #[1, 2, 4, 5, 7, 8]

def fnv (h v : UInt64) : UInt64 := (h ^^^ v) * 1099511628211

def ok (b : Array UInt8) (i : Nat) (d : UInt8) : Bool := Id.run do
  let r := i / 9
  let c := i % 9
  for k in [0:9] do
    if b[r * 9 + k]! == d || b[k * 9 + c]! == d then return false
  let br := r / 3 * 3
  let bc := c / 3 * 3
  for k in [0:9] do
    if b[(br + k / 3) * 9 + bc + k % 3]! == d then return false
  return true

def firstEmpty (b : Array UInt8) : Option Nat := Id.run do
  for i in [0:81] do
    if b[i]! == 0 then return some i
  return none

partial def solveLoop (b : Array UInt8) (nodes : Nat) : Option (Array UInt8) × Nat :=
  match firstEmpty b with
  | none => (some b, nodes)
  | some i => Id.run do
    let mut n := nodes + 1
    for d in [1:10] do
      if ok b i d.toUInt8 then
        let (r, n') := solveLoop (b.set! i d.toUInt8) n
        n := n'
        if r.isSome then return (r, n)
    return (none, n)

partial def solveFn (b : Array UInt8) (nodes : Nat) : Option (Array UInt8) × Nat :=
  match firstEmpty b with
  | none => (some b, nodes)
  | some i =>
    let rec tryD (d : Nat) (n : Nat) : Option (Array UInt8) × Nat :=
      if d > 9 then (none, n)
      else if ok b i d.toUInt8 then
        match solveFn (b.set! i d.toUInt8) n with
        | (some r, n') => (some r, n')
        | (none, n') => tryD (d + 1) n'
      else tryD (d + 1) n
    tryD 1 (nodes + 1)

def board (p : String) : Array UInt8 :=
  (p.toList.map fun ch => (ch.toNat - 48).toUInt8).toArray

def relabel (b : Array UInt8) (a r : Nat) : Array UInt8 :=
  b.map fun d => if d == 0 then 0 else (((d.toNat - 1) * a + r) % 9 + 1).toUInt8

def run (fn : Bool) (reps : Nat) : UInt64 := Id.run do
  let mut acc : UInt64 := 0
  for rep in [0:reps] do
    for p in puzzles do
      let b := relabel (board p) mults[rep % 6]! rep
      let (sol, nodes) := if fn then solveFn b 0 else solveLoop b 0
      acc := fnv acc nodes.toUInt64
      match sol with
      | some s => for d in s do acc := fnv acc d.toUInt64
      | none => acc := fnv acc 0
  return acc

def main (args : List String) : IO Unit := do
  let [mode, reps] := args | throw (IO.userError "usage: Backtrack MODE REPS")
  match mode with
  | "loop" => IO.println (run false reps.toNat!)
  | "fn" => IO.println (run true reps.toNat!)
  | _ => throw (IO.userError s!"unknown mode {mode}")
