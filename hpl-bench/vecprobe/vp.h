#include "../ceiling/c/common.h"
#ifdef V_RESTRICT
#define R restrict
#else
#define R
#endif
#define NOINL __attribute__((noinline))
static inline double get(lean_object* a, size_t i) {
#ifndef V_NOBC
  if (__builtin_expect(i >= arr_size(a), 0)) oob();
#endif
  return ((double*)arr_data(a))[i];
}
static inline lean_object* set(lean_object* a, size_t i, double v) {
#ifndef V_NOBC
  if (__builtin_expect(i >= arr_size(a), 0)) oob();
#endif
#ifndef V_NORC
  a = arr_excl(a);
#endif
  ((double*)arr_data(a))[i] = v;
  return a;
}
static inline void report(double r, uint64_t t0) {
  uint64_t t1 = now_ns(), bits; memcpy(&bits, &r, 8);
  printf("%llu %llu\n", (unsigned long long)bits, (unsigned long long)(t1 - t0));
}
