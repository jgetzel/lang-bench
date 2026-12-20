def step (s : UInt64) : UInt64 := s * 6364136223846793005 + 1442695040888963407

def gen (s : UInt64) (k : Nat) : Nat × UInt64 := Id.run do
  let mut s := s
  let mut n := 0
  for i in [0:k] do
    s := step s
    n := n * 2 ^ 64 + (if i == 0 then (s ||| 1) else s).toNat
  return (n, s)

def pool (s : UInt64) (k : Nat) : Array Nat × UInt64 := Id.run do
  let mut s := s
  let mut xs := #[]
  for _ in [0:64] do
    let (n, s') := gen s k
    s := s'
    xs := xs.push n
  return (xs, s)

def run (op : String) (as bs : Array Nat) (n : Nat) : UInt64 := Id.run do
  let mut h : UInt64 := 0
  for i in [0:n] do
    let a := as[i % 64]!
    let b := bs[(i * 7 + 3) % 64]!
    let r := match op with
      | "add" => a + b
      | "sub" => a - b
      | "mul" => a * b
      | "div" => a / b
      | "mod" => a % b
      | _ => a
    h := h * 31 + r.toUInt64
  return h

def main (args : List String) : IO Unit := do
  let [op, k, n] := args | IO.eprintln "usage: BnOps OP LIMBS N"
  let k := k.toNat!
  let (as, s) := pool 1 (if op == "div" || op == "mod" then 2 * k else k)
  let (bs, _) := pool s k
  let as := if op == "sub" then as.map (· + 2 ^ (64 * k)) else as
  IO.println s!"{run op as bs n.toNat!}"
