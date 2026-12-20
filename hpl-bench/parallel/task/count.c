#include <lean/lean.h>
#include <stdio.h>
extern void *__real_lean_alloc_small_object_core(unsigned);
extern lean_object *__real_lean_alloc_object(size_t);
extern lean_object *__real_lean_copy_sarray(lean_object *, size_t);
extern lean_object *__real_lean_copy_sarray_nonlinear(lean_object *, size_t);
static unsigned long sm, bg, cp;
void *__wrap_lean_alloc_small_object_core(unsigned sz) { __atomic_fetch_add(&sm, 1, __ATOMIC_RELAXED); return __real_lean_alloc_small_object_core(sz); }
lean_object *__wrap_lean_alloc_object(size_t sz) { __atomic_fetch_add(&bg, 1, __ATOMIC_RELAXED); return __real_lean_alloc_object(sz); }
lean_object *__wrap_lean_copy_sarray(lean_object *a, size_t c) { __atomic_fetch_add(&cp, 1, __ATOMIC_RELAXED); return __real_lean_copy_sarray(a, c); }
lean_object *__wrap_lean_copy_sarray_nonlinear(lean_object *a, size_t c) { __atomic_fetch_add(&cp, 1, __ATOMIC_RELAXED); return __real_lean_copy_sarray_nonlinear(a, c); }
__attribute__((destructor)) static void pr(void) { fprintf(stderr, "count small=%lu obj=%lu sarray_copies=%lu\n", sm, bg, cp); }
