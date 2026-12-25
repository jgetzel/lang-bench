import Lake
open Lake DSL System

package hplSwarm where
  moreLinkArgs := #["-Wl,--gc-sections"]
  enableArtifactCache := true
  restoreAllArtifacts := true

def leanerConfig : Lean.NameMap String :=
  [(`build, get_config? build), (`opt, get_config? opt), (`selfopt, get_config? selfopt), (`symbols, get_config? symbols),
   (`args, get_config? args), (`split, get_config? split), (`passcache, get_config? passcache), (`cc, get_config? cc), (`lto, get_config? lto),
   (`leanrt, get_config? leanrt), (`ld, get_config? ld), (`relr, get_config? relr), (`pie, get_config? pie), (`cflags, get_config? cflags)].foldl
    (fun m (k, v) => match v with | some v => m.insert k v | none => m) {}

require leaner from "../../.." with leanerConfig
module_data leanerO : FilePath

def pinned : FilePath := __dir__ / ".." / "src"
def sqlite : FilePath := pinned / ".sqlite"

target shim.o pkg : FilePath := do
  let src ← inputTextFile (pinned / "swarm" / "lean" / "c" / "shim.c")
  buildO (pkg.buildDir / "c" / "shim.o") src #["-I", (sqlite / "include").toString] #["-fPIC", "-O2"] (← getLeanc)

extern_lib libswarmshim pkg := do
  buildStaticLib (pkg.staticLibDir / nameToStaticLib "swarmshim") #[← shim.o.fetch]

lean_lib Claims where
  srcDir := "../src/claim"
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

lean_lib SwarmModel where
  srcDir := "../src/swarm/model"
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

lean_lib SwarmLean where
  srcDir := "../src/swarm/lean"
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe «swarm-lean» where
  srcDir := "../src/swarm/lean"
  root := `Main
  moreLinkArgs := #["@.lake/build/leaner-link.args", s!"-L{sqlite / "lib"}", "-lsqlite3", s!"-Wl,-rpath,{sqlite / "lib"}"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]
