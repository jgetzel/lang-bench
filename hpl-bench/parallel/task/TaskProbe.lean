import LeanerPar

def updLoop (a : FloatArray) (i : Nat) : Nat → FloatArray
  | 0 => a
  | n + 1 => updLoop (a.set! i (a[i]! * 1.0000001 + 1.0)) (i + 1) n

@[noinline] def upd (a : FloatArray) : FloatArray := updLoop a 0 a.size

def stepSerial (a b : FloatArray) : FloatArray × FloatArray := (upd a, upd b)

def stepTask (a b : FloatArray) : FloatArray × FloatArray :=
  let t := Task.spawn fun _ => upd a
  let b' := upd b
  (t.get, b')

def stepJoin (a b : FloatArray) : FloatArray × FloatArray := LeanerPar.join upd upd a b

def framesSerial : Nat → FloatArray → FloatArray → FloatArray × FloatArray
  | 0, a, b => (a, b)
  | k + 1, a, b => let (a, b) := stepSerial a b; framesSerial k a b

def framesTask : Nat → FloatArray → FloatArray → FloatArray × FloatArray
  | 0, a, b => (a, b)
  | k + 1, a, b => let (a, b) := stepTask a b; framesTask k a b

def framesJoin : Nat → FloatArray → FloatArray → FloatArray × FloatArray
  | 0, a, b => (a, b)
  | k + 1, a, b => let (a, b) := stepJoin a b; framesJoin k a b

def sum (a : FloatArray) : Float := a.foldl (· + ·) 0

def main (args : List String) : IO Unit := do
  let mode := args.headD "task"
  let n := (args.getD 1 "100000").toNat!
  let k := (args.getD 2 "100").toNat!
  let a := FloatArray.mk (Array.replicate n 1.0)
  let b := FloatArray.mk (Array.replicate n 2.0)
  let (a, b) := match mode with
    | "serial" => framesSerial k a b
    | "join" => framesJoin k a b
    | _ => framesTask k a b
  IO.println s!"{mode} {sum a} {sum b}"
