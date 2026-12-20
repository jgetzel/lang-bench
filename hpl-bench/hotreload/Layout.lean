import Lean
open Lean
partial def go (env : Environment) (mod : Name) (c : Name) (seen : Array Name) : Array Name × String := Id.run do
  if seen.contains c then return (seen, "")
  let some (.inductInfo i) := env.find? c | return (seen, "")
  let mut seen := seen.push c
  let mut s := s!"{c}["
  for k in i.ctors do
    let some (.ctorInfo ci) := env.find? k | continue
    s := s ++ s!"{k}:{ci.type};"
    for d in ci.type.getUsedConstants do
      if (env.getModuleIdxFor? d).map (env.header.moduleNames[·.toNat]!) == some mod then
        let (seen', s') := go env mod d seen
        seen := seen'; s := s ++ s'
  return (seen, s ++ "]")
def main (args : List String) : IO Unit := do
  initSearchPath (← findSysroot)
  let env ← importModules #[{ module := args[0]!.toName }] {}
  IO.println (go env args[0]!.toName args[1]!.toName #[]).2
