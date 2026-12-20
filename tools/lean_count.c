// Linked into the -count build of a Lean program with -Wl,--wrap=lean_alloc_object,--wrap=lean_alloc_small_object_core:
// counts the allocations the compiled code asks for (not those made inside the runtime library) and prints "allocs=N" to stderr at exit.
#include <stdio.h>
#include <stddef.h>
extern void *__real_lean_alloc_object(size_t);
extern void *__real_lean_alloc_small_object_core(unsigned);
static unsigned long n;
void *__wrap_lean_alloc_object(size_t sz) { n++; return __real_lean_alloc_object(sz); }
void *__wrap_lean_alloc_small_object_core(unsigned sz) { n++; return __real_lean_alloc_small_object_core(sz); }
__attribute__((destructor)) static void report(void) { fprintf(stderr, "allocs=%lu\n", n); }
