#include <stddef.h>
__attribute__((noreturn, cold)) void oob(void);
#ifdef SIGNED
typedef long idx;
#else
typedef size_t idx;
#endif
void mm_c(double* __restrict c, const double* __restrict b, double aik, idx n, size_t sc, size_t sb) {
  for (idx j = 0; j < n; j++) {
#ifdef BC
    if ((size_t)j >= sc || (size_t)j >= sb) oob();
#endif
    c[j] = c[j] + aik * b[j];
  }
}
