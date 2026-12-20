import Lake
open Lake DSL System

package hplCommunity where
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

def hplArgsOf (m : Lean.Name) : Option (Array String) :=
  if m.getRoot == `Batteries && (m.components.any fun c => [`Tactic, `Linter, `Lean, `Util].contains c) then none else some #[]

module_facet leanerArgs (mod : Module) : Option (Array String) := return .pure (hplArgsOf mod.name)


lean_lib Vendored where
  srcDir := "../src"
  roots := #[`CommJson, `Batteries, `Parser]
  globs := #[.submodules `CommJson, .submodules `Batteries, .submodules `Parser]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe cjson where
  srcDir := "../src"
  root := `JsonDriver
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe batdata where
  srcDir := "../src"
  root := `BatDriver
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe parsercsv where
  srcDir := "../src"
  root := `ParserDriver
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]


lean_exe parsercsvceil where
  srcDir := "../src"
  root := `ParserDriverCeil
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

lean_exe parsercsvdirect where
  srcDir := "../src"
  root := `ParserDriverDirect
  moreLinkArgs := #["@.lake/build/leaner-link.args"]
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]
