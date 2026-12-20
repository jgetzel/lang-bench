import Lake
open Lake DSL System

package hplBench where
  moreLinkArgs := #["-Wl,--gc-sections"]
  enableArtifactCache := true
  restoreAllArtifacts := true
  srcDir := "../lean"

def leanerConfig : Lean.NameMap String :=
  [(`build, get_config? build), (`opt, get_config? opt), (`selfopt, get_config? selfopt), (`symbols, get_config? symbols),
   (`args, get_config? args), (`split, get_config? split), (`passcache, get_config? passcache), (`cc, get_config? cc), (`lto, get_config? lto),
   (`leanrt, get_config? leanrt), (`ld, get_config? ld), (`relr, get_config? relr), (`pie, get_config? pie), (`cflags, get_config? cflags)].foldl
    (fun m (k, v) => match v with | some v => m.insert k v | none => m) {}

require leaner from "../.." with leanerConfig
module_data leanerO : FilePath

def hplKernels : Lean.Name → Option (Array String)
  | `NBody => some #["--decl", "advance", "--decl", "energy", "--decl", "offsetMomentum"]
  | `Parser => some #["--decl", "gen", "--decl", "parse"]
  | `Sha256 => some #["--decl", "sha256", "--decl", "compress", "--decl", "rotr"]
  | `Matmul => some #["--decl", "matmul", "--decl", "fill"]
  | `HashMapBench => some #["-Z", "decl-like=main.spec_4", "-Z", "decl-like=main.spec_5"]
  | `QSort => some #["--decl", "gen", "--decl", "qsort", "-Z", "decl-like=loop._at_.main"]
  | `BinaryTrees => some #["--decl", "make", "--decl", "check", "-Z", "decl-like=loop._at_.main", "-Z", "decl-like=repeatM.erased._at_.main"]
  | `SpectralNorm => some #["--decl", "mulAv", "--decl", "mulAtv", "--decl", "mulAtAv", "-Z", "decl-like=loop._at_.main"]
  | `PersistentTree => some #["--decl", "Tree.insert", "--decl", "Tree.find", "-Z", "decl-like=Range.forIn'.loop._at_.main",
      "--decl", "_private.Init.Data.Array.Basic.0.Array.forIn'Unsafe.loop._at_.main.spec_2"]
  | `Tokenizer => some #["--decl", "lex", "--decl", "gen"]
  | `Prefix => some #["-Z", "decl-like=loop._at_.main", "-Z", "decl-like=List.foldl._at_.main"]
  | `Pipeline => some #["--decl", "kernel", "--decl", "gen"]
  | `ZipDot => some #["--decl", "kernel", "--decl", "gen"]
  | `Fannkuch => some #["--decl", "fannkuch", "-Z", "decl-like=_at_.fannkuch"]
  | _ => none

def hplArgsOf (m : Lean.Name) : Option (Array String) :=
  if (get_config? kernels).isSome then hplKernels m else some #[]

module_facet leanerArgs (mod : Module) : Option (Array String) := return .pure (hplArgsOf mod.name)

@[default_target]
lean_exe nbody where
  root := `NBody
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe parser where
  root := `Parser
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe sha256 where
  root := `Sha256
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe hashmap where
  root := `HashMapBench
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe matmul where
  root := `Matmul
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]


@[default_target]
lean_exe qsort where
  root := `QSort
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe binarytrees where
  root := `BinaryTrees
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe spectral where
  root := `SpectralNorm
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe persistent where
  root := `PersistentTree
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe tokenizer where
  root := `Tokenizer
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe «prefix» where
  root := `Prefix
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe pipeline where
  root := `Pipeline
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe zipdot where
  root := `ZipDot
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]

@[default_target]
lean_exe fannkuch where
  root := `Fannkuch
  nativeFacets := fun _ => #[(⟨Module.facetKind ++ `leanerO, FamilyOut.fam_eq⟩ : ModuleFacet FilePath)]
