/* Copied from high-perf-lean tests/annot_stub.c at 927a97d8; linked into hpl builds. */
/* Test binaries only: the runtime initializers of Leaner.Annot.CLayout, Leaner.Annot.NoAlloc and Leaner.Annot. The attribute modules'
   attributes live in their meta phase, so their runtime part only initializes Init, which the program's own initializer does
   too; linking the modules' real objects would pull in Lean's compiler for the meta code (research/11 P6). Leaner.Annot's only
   code is `copy`, which programs linking this stub do not call. */
#include <lean/lean.h>
LEAN_EXPORT lean_object* runtime_initialize_hpl_Hpl_Annot_CLayout(uint8_t builtin) { (void)builtin; return lean_io_result_mk_ok(lean_box(0)); }
LEAN_EXPORT lean_object* runtime_initialize_hpl_Hpl_Annot_NoAlloc(uint8_t builtin) { (void)builtin; return lean_io_result_mk_ok(lean_box(0)); }
LEAN_EXPORT lean_object* runtime_initialize_hpl_Hpl_Annot(uint8_t builtin) { (void)builtin; return lean_io_result_mk_ok(lean_box(0)); }
