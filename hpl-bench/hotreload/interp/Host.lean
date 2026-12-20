import Lean
import State
open Lean
def sumE (es : Array Entity) : Float := es.foldl (fun a e => a + e.x + e.y + e.vy) 0.0
def nowMs : IO Float := do return (← IO.monoNanosNow).toFloat / 1e6

unsafe def load (dir : String) (gravity : String) : IO (Array Entity → Array Entity) := do
  let t0 ← nowMs
  let src ← IO.FS.readFile s!"{dir}/Gameplay.lean.in"
  IO.FS.writeFile s!"{dir}/Gameplay.lean" (src.replace "GRAVITY" gravity)
  let o ← IO.Process.output { cmd := "lean", args := #["-o", s!"{dir}/Gameplay.olean", s!"{dir}/Gameplay.lean"], env := #[("LEAN_PATH", some dir)] }
  if o.exitCode != 0 then throw (IO.userError o.stderr)
  let t1 ← nowMs
  searchPathRef.set [dir, (← findSysroot) / "lib" / "lean"]
  let env ← importModules #[{ module := `Gameplay }] {}
  let t2 ← nowMs
  let f ← IO.ofExcept <| env.evalConst (Array Entity → Array Entity) {} `tick
  IO.println s!"reload gravity='{gravity}' recompile_ms={t1 - t0} import_ms={t2 - t1} evalConst_ms={(← nowMs) - t2}"
  return f

unsafe def main (args : List String) : IO Unit := do
  let dir := args[0]!; let n := args[1]!.toNat!; let frames := args[2]!.toNat!
  let mut es : Array Entity := (Array.range n).map fun i => { x := i.toFloat, y := (i * 7 % 1000).toFloat, vx := 30.0, vy := 20.0, hp := 100, kind := (i % 4).toUInt8 }
  let mut tick ← load dir ""
  for f in [0:frames] do
    if f == 3 then
      IO.println s!"frame 3 before reload sum={sumE es}"
      tick ← load dir "- 50.0 / 60.0"
      IO.println s!"frame 3 after reload sum={sumE es}"
    es := tick es
  IO.println s!"end sum={sumE es}"
