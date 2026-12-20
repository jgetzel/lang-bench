#include <lean/lean.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <math.h>

static inline uint64_t now_ns(void) {
  struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t);
  return (uint64_t)t.tv_sec * 1000000000ull + (uint64_t)t.tv_nsec;
}
static inline uint64_t arg_n(int argc, char** argv, uint64_t dflt) { return argc > 1 ? strtoull(argv[1], 0, 10) : dflt; }
#define LCG(s) ((s) * 6364136223846793005ull + 1442695040888963407ull)

__attribute__((noreturn, cold, noinline)) static void oob(void) { lean_internal_panic("index out of bounds"); }

static inline lean_object* arr_alloc(size_t esz, size_t n) { return lean_alloc_sarray(esz, n, n); }
static inline void* arr_data(lean_object* a) { return lean_sarray_cptr(a); }
static inline size_t arr_size(lean_object* a) { return lean_sarray_size(a); }
static inline lean_object* arr_excl(lean_object* a) { return lean_sarray_ensure_exclusive(a); }
