#include "common.h"

static inline double get(lean_object* a, size_t i) {
  if (__builtin_expect(i >= arr_size(a), 0)) oob();
  return ((double*)arr_data(a))[i];
}
static inline lean_object* set(lean_object* a, size_t i, double v) {
  if (__builtin_expect(i >= arr_size(a), 0)) oob();
  a = arr_excl(a);
  ((double*)arr_data(a))[i] = v;
  return a;
}

static lean_object* fill(size_t n, size_t seed) {
  lean_object* a = arr_alloc(8, n * n);
  for (size_t i = 0; i < n * n; i++) ((double*)arr_data(a))[i] = (double)((i * 7 + seed) % 13) / 8.0;
  return a;
}

static lean_object* matmul(size_t n, lean_object* a, lean_object* b) {
  lean_object* c = arr_alloc(8, n * n);
  memset(arr_data(c), 0, n * n * 8);
  for (size_t i = 0; i < n; i++)
    for (size_t k = 0; k < n; k++) {
      double aik = get(a, i * n + k);
      if (i * n + n > arr_size(c) || k * n + n > arr_size(b)) oob();
      for (size_t j = 0; j < n; j++) {
        c = arr_excl(c);
        double* cp = (double*)arr_data(c);
        cp[i * n + j] = cp[i * n + j] + aik * ((double*)arr_data(b))[k * n + j];
      }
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
  uint64_t t1 = now_ns();
  uint64_t bits; memcpy(&bits, &sum, 8);
  printf("%llu %llu\n", (unsigned long long)bits, (unsigned long long)(t1 - t0));
  return 0;
}
