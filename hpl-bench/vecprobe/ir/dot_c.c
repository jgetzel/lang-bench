#include <stddef.h>
__attribute__((noreturn, cold)) void oob(void);
#ifdef SIGNED
typedef long idx;
#else
typedef size_t idx;
#endif
double dot_c(const double* __restrict a, const double* __restrict p, idx n, size_t sa, size_t sp) {
#ifdef REASSOC
#pragma clang fp reassociate(on)
#endif
  double d = 0;
#ifdef DEREF
  __builtin_assume_dereferenceable(a, sa * 8);
  __builtin_assume_dereferenceable(p, sp * 8);
#endif
  for (idx i = 0; i < n; i++) {
#ifdef BC
    if ((size_t)i >= sa || (size_t)i >= sp) oob();
#endif
    d = d + a[i] * p[i];
  }
  return d;
}
