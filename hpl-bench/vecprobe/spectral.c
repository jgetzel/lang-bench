#include "vp.h"
static inline double evalA(size_t i, size_t j) { return 1.0 / (double)((i + j) * (i + j + 1) / 2 + i + 1); }
NOINL static lean_object* mulAv(size_t n, lean_object* R v) {
  lean_object* r = lean_alloc_sarray(8, 0, n);
  for (size_t i = 0; i < n; i++) {
    double s = 0;
    for (size_t j = 0; j < n; j++) s = s + evalA(i, j) * get(v, j);
    r = lean_float_array_push(r, s);
  }
  return r;
}
NOINL static lean_object* mulAtv(size_t n, lean_object* R v) {
  lean_object* r = lean_alloc_sarray(8, 0, n);
  for (size_t i = 0; i < n; i++) {
    double s = 0;
    for (size_t j = 0; j < n; j++) s = s + evalA(j, i) * get(v, j);
    r = lean_float_array_push(r, s);
  }
  return r;
}
static lean_object* mulAtAv(size_t n, lean_object* v) { return mulAtv(n, mulAv(n, v)); }
int main(int argc, char** argv) {
  size_t n = arg_n(argc, argv, 1000);
  uint64_t t0 = now_ns();
  lean_object* u = arr_alloc(8, n);
  for (size_t i = 0; i < n; i++) ((double*)arr_data(u))[i] = 1.0;
  lean_object* v = u;
  for (int k = 0; k < 10; k++) { v = mulAtAv(n, u); u = mulAtAv(n, v); }
  double vbv = 0, vv = 0;
  for (size_t i = 0; i < n; i++) { vbv = vbv + get(u, i) * get(v, i); vv = vv + get(v, i) * get(v, i); }
  report(sqrt(vbv / vv), t0);
  return 0;
}
