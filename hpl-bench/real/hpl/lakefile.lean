import Lake
open Lake DSL System

package hplReal where
  moreLinkArgs := #["-Wl,--gc-sections"]
  enableArtifactCache := true
  restoreAllArtifacts := true
  srcDir := "../lean"

def leanerConfig : Lean.NameMap String :=
  [(`build, get_config? build), (`opt, get_config? opt), (`selfopt, get_config? selfopt), (`symbols, get_config? symbols),
   (`args, get_config? args), (`split, get_config? split), (`passcache, get_config? passcache), (`cc, get_config? cc), (`lto, get_config? lto),
   (`leanrt, get_config? leanrt), (`ld, get_config? ld), (`relr, get_config? relr), (`pie, get_config? pie), (`cflags, get_config? cflags)].foldl
    (fun m (k, v) => match v with | some v => m.insert k v | none => m) {}

require leaner from "../../.." with leanerConfig
module_data leanerO : FilePath

@[default_target]
lean_exe json where
  root := `Json
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe regex where
  root := `Regex
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe interp where
  root := `Interp
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe dijkstra where
  root := `Dijkstra
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe bytecodevm where
  root := `BytecodeVM
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe csv where
  root := `Csv
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe ray where
  root := `Ray
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe kruskal where
  root := `Kruskal
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe textstats where
  root := `TextStats
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe deriv where
  root := `Deriv
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe queens where
  root := `Queens
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe sim where
  root := `Sim
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe pretty where
  root := `Pretty
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe rules where
  root := `Rules
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

lean_exe queensceil where
  root := `QueensCeil
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

lean_exe rulesceil where
  root := `RulesCeil
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

lean_exe textstatsceil where
  root := `TextStatsCeil
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

lean_exe rulesceil1 where
  root := `RulesCeil1
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]
