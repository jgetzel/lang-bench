#include <lean/lean.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <time.h>

static inline uint64_t now_ns(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return (uint64_t)t.tv_sec * 1000000000ull + t.tv_nsec; }

static double heavy(double x) { for (int i = 0; i < 64; i++) x = x * 1.0000001 + 0.5 / (1.0 + x * x); return x; }

typedef struct { size_t n; const double *a, *b, *in; double* out; size_t lo, hi; int map; } job;

static void run(job* j) {
  size_t n = j->n;
  if (j->map) { for (size_t i = j->lo; i < j->hi; i++) j->out[i] = heavy(j->in[i]); return; }
  for (size_t i = j->lo; i < j->hi; i++)
    for (size_t k = 0; k < n; k++) {
      double aik = j->a[i * n + k];
      for (size_t l = 0; l < n; l++) j->out[i * n + l] += aik * j->b[k * n + l];
    }
}
static void* thr(void* p) { run((job*)p); return 0; }

int main(int argc, char** argv) {
  int map = strcmp(argv[1], "map") == 0;
  int threads = atoi(argv[2]);
  size_t n = argc > 3 ? strtoull(argv[3], 0, 10) : (map ? 1048576 : 512);
  size_t len = map ? n : n * n;
  lean_object *a = 0, *b = 0, *in = 0;
  if (map) { in = lean_alloc_sarray(8, n, n); for (size_t i = 0; i < n; i++) ((double*)lean_sarray_cptr(in))[i] = (double)((i * 7) % 13) / 8.0; }
  else {
    a = lean_alloc_sarray(8, len, len); b = lean_alloc_sarray(8, len, len);
    for (size_t i = 0; i < len; i++) { ((double*)lean_sarray_cptr(a))[i] = (double)((i * 7 + n + 1) % 13) / 8.0; ((double*)lean_sarray_cptr(b))[i] = (double)((i * 7 + n + 2) % 13) / 8.0; }
  }
  uint64_t t0 = now_ns();
  lean_object* c = lean_alloc_sarray(8, len, len);
  memset((double*)lean_sarray_cptr(c), 0, len * 8);
  size_t units = n;
  int T = threads ? threads : 1;
  job js[64]; pthread_t th[64];
  for (int t = 0; t < T; t++)
    js[t] = (job){n, a ? (double*)lean_sarray_cptr(a) : 0, b ? (double*)lean_sarray_cptr(b) : 0, in ? (double*)lean_sarray_cptr(in) : 0, (double*)lean_sarray_cptr(c), units * t / T, units * (t + 1) / T, map};
  if (threads == 0) run(&js[0]);
  else {
    for (int t = 0; t < T; t++) pthread_create(&th[t], 0, thr, &js[t]);
    for (int t = 0; t < T; t++) pthread_join(th[t], 0);
  }
  if (!lean_is_exclusive(c)) { fprintf(stderr, "c lost uniqueness\n"); return 1; }
  double sum = 0; for (size_t i = 0; i < len; i++) sum = sum + ((double*)lean_sarray_cptr(c))[i];
  uint64_t t1 = now_ns();
  uint64_t bits; memcpy(&bits, &sum, 8);
  printf("%llu %llu\n", (unsigned long long)bits, (unsigned long long)(t1 - t0));
  return 0;
}
