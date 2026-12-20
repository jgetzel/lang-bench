#include "vp.h"
static lean_object* fill(size_t n, size_t seed) {
  lean_object* a = arr_alloc(8, n * n);
  for (size_t i = 0; i < n * n; i++) ((double*)arr_data(a))[i] = (double)((i * 7 + seed) % 13) / 8.0;
  return a;
}
NOINL static lean_object* matmul(size_t n, lean_object* R a, lean_object* R b) {
  lean_object* R c = arr_alloc(8, n * n);
  memset(arr_data(c), 0, n * n * 8);
#ifdef V_CACHE
  size_t sc = arr_size(c), sb = arr_size(b);
  double* R cd = (double*)arr_data(c);
  const double* R bd = (const double*)arr_data(b);
#endif
  for (size_t i = 0; i < n; i++)
    for (size_t k = 0; k < n; k++) {
      double aik = get(a, i * n + k);
#ifdef V_HOIST
      if (i * n + n > arr_size(c) || k * n + n > arr_size(b)) oob();
      c = arr_excl(c);
      double* R cp = (double*)arr_data(c) + i * n;
      const double* R bp = (const double*)arr_data(b) + k * n;
      for (size_t j = 0; j < n; j++)
        cp[j] = cp[j] + aik * bp[j];
#elif defined V_CACHE
      for (size_t j = 0; j < n; j++) {
        size_t ic = i * n + j, ib = k * n + j;
        if (ic >= sc || ib >= sb) oob();
        cd[ic] = cd[ic] + aik * bd[ib];
      }
#else
      for (size_t j = 0; j < n; j++)
        c = set(c, i * n + j, get(c, i * n + j) + aik * get(b, k * n + j));
#endif
    }
  return c;
}
int main(int argc, char** argv) {
  size_t n = arg_n(argc, argv, 512);
  lean_object* a = fill(n, n + 1);
  lean_object* b = fill(n, n + 2);
  uint64_t t0 = now_ns();
  lean_object* c = matmul(n, a, b);
  double sum = 0;
  for (size_t i = 0; i < n * n; i++) sum = sum + get(c, i);
  report(sum, t0);
  return 0;
}
