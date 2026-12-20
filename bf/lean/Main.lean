/-! Brainfuck interpreter: parse the program file into a tree of operations, run it on a growing tape of ints, print the
checksum of what it printed. The design of kostya/benchmarks brainfuck/bf.c (its quiet mode); written for this suite. -/

inductive Op where
  | inc (n : Int32)
  | move (n : Int)
  | print
  | loop (body : Array Op)

/-- The operations from byte `i` to the matching `]` or the end, and the index after them. -/
partial def parse (code : ByteArray) (i : Nat) (ops : Array Op) : Array Op × Nat :=
  if h : i < code.size then
    let c := Char.ofNat code[i].toNat
    if c == '+' then parse code (i + 1) (ops.push (.inc 1))
    else if c == '-' then parse code (i + 1) (ops.push (.inc (-1)))
    else if c == '>' then parse code (i + 1) (ops.push (.move 1))
    else if c == '<' then parse code (i + 1) (ops.push (.move (-1)))
    else if c == '.' then parse code (i + 1) (ops.push .print)
    else if c == '[' then
      let (body, j) := parse code (i + 1) #[]
      parse code j (ops.push (.loop body))
    else if c == ']' then (ops, i + 1)
    else parse code (i + 1) ops
  else (ops, i)

structure Machine where
  tape : Array Int32
  pos : Nat
  sum1 : Int32
  sum2 : Int32

partial def eval (ops : Array Op) (m : Machine) : Machine := Id.run do
  let ⟨tape, pos, sum1, sum2⟩ := m
  let mut tape := tape
  let mut pos := pos
  let mut sum1 := sum1
  let mut sum2 := sum2
  for op in ops do
    match op with
    | .inc n => tape := tape.modify pos (· + n)
    | .move n =>
      pos := (pos + n).toNat
      if pos >= tape.size then tape := tape ++ Array.replicate tape.size 0
    | .loop body =>
      while tape[pos]! != 0 do
        let ⟨t, p, s1, s2⟩ := eval body ⟨tape, pos, sum1, sum2⟩
        tape := t
        pos := p
        sum1 := s1
        sum2 := s2
    | .print =>
      sum1 := (sum1 + tape[pos]!) % 255
      sum2 := (sum2 + sum1) % 255
  return ⟨tape, pos, sum1, sum2⟩

def main (args : List String) : IO UInt32 := do
  let [path] := args | do IO.eprintln "usage: bf FILE"; return 1
  let code ← IO.FS.readBinFile path
  let (ops, _) := parse code 0 #[]
  let m := eval ops ⟨#[0], 0, 0, 0⟩
  IO.println s!"Output checksum: {(m.sum2 <<< 8) ||| m.sum1}"
  return 0
