import Lake
open Lake DSL System

package hplVendor where
  enableArtifactCache := true  -- an hpl object is found by the hash of its C + arguments + compiler, from any checkout
  restoreAllArtifacts := true  -- hpl and the linker read the files in the build directory
  srcDir := "."

def leanerConfig : Lean.NameMap String :=
  [(`build, get_config? build), (`opt, get_config? opt), (`selfopt, get_config? selfopt), (`symbols, get_config? symbols),
   (`args, get_config? args), (`split, get_config? split), (`passcache, get_config? passcache), (`cc, get_config? cc), (`lto, get_config? lto),
   (`leanrt, get_config? leanrt), (`ld, get_config? ld), (`relr, get_config? relr), (`pie, get_config? pie), (`cflags, get_config? cflags)].foldl
    (fun m (k, v) => match v with | some v => m.insert k v | none => m) {}

require leaner from "../../.." with leanerConfig
/-- The type of the `leanerO` facet, which package `hpl` defines (`nativeFacets` below names it). -/
module_data leanerO : FilePath

@[default_target]
lean_exe csv where
  root := `CsvV
  moreLinkArgs := #["@.lake/build/leaner-link.args"]  -- the release strip, root lakefile `writeLinkArgs`
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe json where
  root := `JsonV
  moreLinkArgs := #["@.lake/build/leaner-link.args"]  -- the release strip, root lakefile `writeLinkArgs`
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe interp where
  root := `InterpV
  moreLinkArgs := #["@.lake/build/leaner-link.args"]  -- the release strip, root lakefile `writeLinkArgs`
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

