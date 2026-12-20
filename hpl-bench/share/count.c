#include <stdio.h>
#include <stddef.h>
static unsigned long allocs, bytes;
#define W1(F) extern void *__real_##F(size_t); void *__wrap_##F(size_t sz) { allocs++; bytes += sz; return __real_##F(sz); }
W1(malloc)
#ifdef COUNT_MI
W1(mi_malloc) W1(mi_malloc_small) W1(mi_zalloc) W1(mi_zalloc_small)
#endif
#define W2(F) extern void *__real_##F(size_t, size_t); void *__wrap_##F(size_t n, size_t sz) { allocs++; bytes += n * sz; return __real_##F(n, sz); }
W2(calloc)
#ifdef COUNT_MI
W2(mi_calloc)
#endif
extern void *__real_realloc(void *, size_t);
void *__wrap_realloc(void *p, size_t sz) { allocs++; bytes += sz; return __real_realloc(p, sz); }
#ifdef COUNT_MI
extern void *__real_mi_realloc(void *, size_t);
void *__wrap_mi_realloc(void *p, size_t sz) { allocs++; bytes += sz; return __real_mi_realloc(p, sz); }
#endif
#ifdef COUNT_LEAN
extern void *__real_lean_alloc_small_object_core(unsigned);
void *__wrap_lean_alloc_small_object_core(unsigned sz) { allocs++; bytes += sz; return __real_lean_alloc_small_object_core(sz); }
#endif
__attribute__((destructor)) static void report(void) { fprintf(stderr, "share-count allocs=%lu bytes=%lu\n", allocs, bytes); }
