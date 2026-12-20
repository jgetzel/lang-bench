import Lake
open Lake DSL System

package hplFixed where
  enableArtifactCache := true
  restoreAllArtifacts := true
  srcDir := "../lean"

def hplConfig : Lean.NameMap String :=
  [(`build, get_config? build), (`opt, get_config? opt), (`selfopt, get_config? selfopt), (`symbols, get_config? symbols),
   (`args, get_config? args), (`split, get_config? split), (`passcache, get_config? passcache), (`cc, get_config? cc), (`lto, get_config? lto),
   (`leanrt, get_config? leanrt), (`ld, get_config? ld), (`relr, get_config? relr), (`pie, get_config? pie), (`cflags, get_config? cflags)].foldl
    (fun m (k, v) => match v with | some v => m.insert k v | none => m) {}

require hpl from "../../../.." with hplConfig
module_data hplO : FilePath

@[default_target]
lean_exe dijkstra where
  root := `Dijkstra
  moreLinkArgs := #["@.lake/build/hpl-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `hplO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe bytecodevm where
  root := `BytecodeVM
  moreLinkArgs := #["@.lake/build/hpl-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `hplO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe csv where
  root := `Csv
  moreLinkArgs := #["@.lake/build/hpl-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `hplO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe kruskal where
  root := `Kruskal
  moreLinkArgs := #["@.lake/build/hpl-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `hplO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]
