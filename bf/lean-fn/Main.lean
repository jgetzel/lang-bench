/-! Brainfuck interpreter in functional style: the program is a list of characters parsed into a list of operations, the
machine is an immutable record and running is a fold of `step` over the operations. The tape stays an `Array` (random
access). Same operations and checksum as ../lean/Main.lean. -/

inductive Op where
  | inc (n : Int32)
  | move (n : Int)
  | print
  | loop (body : List Op)

def Op.ofChar? : Char → Option Op
  | '+' => some (.inc 1)
  | '-' => some (.inc (-1))
  | '>' => some (.move 1)
  | '<' => some (.move (-1))
  | '.' => some .print
  | _ => none

/-- The operations up to the matching `]` or the end, and the text after them. -/
partial def parse : List Char → List Op × List Char
  | [] => ([], [])
  | ']' :: cs => ([], cs)
  | '[' :: cs =>
    let (body, cs) := parse cs
    let (ops, cs) := parse cs
    (.loop body :: ops, cs)
  | c :: cs =>
    let (ops, cs) := parse cs
    ((Op.ofChar? c).toList ++ ops, cs)

structure Machine where
  tape : Array Int32
  pos : Nat
  sum1 : Int32
  sum2 : Int32

partial def step (m : Machine) : Op → Machine
  | .inc n => { m with tape := m.tape.modify m.pos (· + n) }
  | .move n =>
    let pos := (m.pos + n).toNat
    { m with pos, tape := if pos >= m.tape.size then m.tape ++ Array.replicate m.tape.size 0 else m.tape }
  | .print =>
    let sum1 := (m.sum1 + m.tape[m.pos]!) % 255
    { m with sum1, sum2 := (m.sum2 + sum1) % 255 }
  | .loop body => if m.tape[m.pos]! == 0 then m else step (body.foldl step m) (.loop body)

def main (args : List String) : IO UInt32 := do
  let [path] := args | do IO.eprintln "usage: bf FILE"; return 1
  let (ops, _) := parse (← IO.FS.readFile path).toList
  let m := ops.foldl step ⟨#[0], 0, 0, 0⟩
  IO.println s!"Output checksum: {(m.sum2 <<< 8) ||| m.sum1}"
  return 0
