import Lake
open Lake DSL System

package hplBench where
  enableArtifactCache := true
  restoreAllArtifacts := true
  srcDir := ".."

def leanerConfig : Lean.NameMap String :=
  [(`build, get_config? build), (`opt, get_config? opt), (`selfopt, get_config? selfopt), (`symbols, get_config? symbols),
   (`args, get_config? args), (`split, get_config? split), (`passcache, get_config? passcache), (`cc, get_config? cc), (`lto, get_config? lto),
   (`leanrt, get_config? leanrt), (`ld, get_config? ld), (`relr, get_config? relr), (`pie, get_config? pie), (`cflags, get_config? cflags)].foldl
    (fun m (k, v) => match v with | some v => m.insert k v | none => m) {}

require leaner from "../../.." with leanerConfig
module_data leanerO : FilePath

def deferArgs : Array String := match get_config? defer with
  | some b => #["--defer-free", s!"step={b}"]
  | none => #[]

def hplArgsOf : Lean.Name → Option (Array String)
  | `Game => some <| deferArgs ++ #["--decl", "step", "--decl", "integrate", "--decl", "broadPhase", "--decl", "applyDamage", "--decl", "spawnTo", "--decl", "buildTree", "--decl", "walk", "--decl", "treeSum", "--decl", "bounce", "--decl", "cellOf", "--decl", "checksum", "--decl", "spawn", "--decl", "next", "--decl", "unit", "--decl", "mix"]
  | _ => none

module_facet leanerArgs (mod : Module) : Option (Array String) := return .pure (hplArgsOf mod.name)

@[default_target]
lean_exe game where
  root := `Game
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]
