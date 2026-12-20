import Lean
import @IMPORT@
open Lean

unsafe def main (args : List String) : IO UInt32 := do
  let [file] := args | IO.eprintln "usage: elabdriver FILE.lean"; return 2
  initSearchPath (← findSysroot)
  enableInitializersExecution
  let input ← IO.FS.readFile file
  let env? ← Lean.Elab.runFrontend input {} file `_breadth_test
  return if env?.isSome then 0 else 1
