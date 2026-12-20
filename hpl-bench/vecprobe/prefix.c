#include "vp.h"
NOINL static lean_object* scan(size_t n, lean_object* R a, lean_object* R p) {
  double run = 0;
  for (size_t i = 0; i < n; i++) {
    run = run + get(a, i);
    p = set(p, i, run);
  }
  return p;
}
NOINL static double dot(size_t n, lean_object* R a, lean_object* R p) {
  double d = 0;
  for (size_t i = 0; i < n; i++)
    d = d + get(a, i) * get(p, i);
  return d;
}
int main(int argc, char** argv) {
  size_t n = arg_n(argc, argv, 16777216);
  lean_object* a = arr_alloc(8, n);
  for (size_t i = 0; i < n; i++) ((double*)arr_data(a))[i] = (double)((i * 7 + 3) % 13) / 8.0;
  uint64_t t0 = now_ns();
  lean_object* p = arr_alloc(8, n);
  memset(arr_data(p), 0, n * 8);
  p = scan(n, a, p);
  report(dot(n, a, p), t0);
  return 0;
}
