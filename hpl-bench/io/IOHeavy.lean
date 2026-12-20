partial def copyLines (h o : IO.FS.Handle) (n bytes : Nat) : IO (Nat × Nat) := do
  let l ← h.getLine
  if l.isEmpty then return (n, bytes)
  if l.length % 2 == 0 then o.putStr l else o.putStr (l.trimAscii.toString ++ "\n")
  copyLines h o (n + 1) (bytes + l.utf8ByteSize)

partial def chunks (h : IO.FS.Handle) (k tot a : Nat) : IO (Nat × Nat × Nat) := do
  let c ← h.read 4096
  if c.isEmpty then return (k, tot, a)
  chunks h (k + 1) (tot + c.size) (c.foldl (fun a b => if b == 97 then a + 1 else a) a)

def main (args : List String) : IO UInt32 := do
  let [src, dst] := args | throw (IO.userError "IOHeavy: SRC DST")
  let (n, bytes) ← IO.FS.withFile src .read fun h => IO.FS.withFile dst .write fun o => copyLines h o 0 0
  let all ← IO.FS.readFile dst
  let ls ← IO.FS.lines dst
  let (k, tot, a) ← IO.FS.withFile dst .read fun h => chunks h 0 0 0
  IO.println s!"{n} {bytes} {all.utf8ByteSize} {ls.size} {k} {tot} {a}"
  return 0
