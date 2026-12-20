#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <time.h>
static double *A, *C; static long K; static int cheap;
typedef struct { long lo, hi; } rg;
static void body(long lo, long hi) {
  for (long i = lo; i < hi; i++) {
    double x = A[i];
    if (cheap) x = x * 2.0 + 0.0; else for (long j = 0; j < K; j++) x = x * 1.0000001 + 0.5 / (1.0 + x * x);
    C[i] = x;
  }
}
static void *run(void *p) { rg *r = p; body(r->lo, r->hi); return 0; }
static uint64_t now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1000000000ull + t.tv_nsec; }
static void call(long n, int th) {
  if (th == 0) { body(0, n); return; }
  pthread_t t[64]; rg r[64];
  for (int i = 0; i < th; i++) { r[i].lo = n * i / th; r[i].hi = n * (i + 1) / th; pthread_create(&t[i], 0, run, &r[i]); }
  for (int i = 0; i < th; i++) pthread_join(t[i], 0);
}
int main(int argc, char **argv) {
  cheap = !strcmp(argv[1], "cheap"); int th = atoi(argv[2]); long n = atol(argv[3]); K = argc > 4 ? atol(argv[4]) : 1;
  A = malloc(n * 8); C = malloc(n * 8);
  for (long i = 0; i < n; i++) A[i] = (double)((i * 7) % 13) / 8.0;
  uint64_t t0 = now(); call(n, th); uint64_t pr = now() - t0;
  long reps = 20000000 / (pr + 1); if (reps < 5) reps = 5; if (reps > 2000) reps = 2000;
  uint64_t best = ~0ull; for (long r = 0; r < reps; r++) { t0 = now(); call(n, th); uint64_t d = now() - t0; if (d < best) best = d; }
  double s = 0; for (long i = 0; i < n; i++) s += C[i];
  uint64_t bits; memcpy(&bits, &s, 8);
  printf("%s c %d %ld %ld %llu %llu\n", argv[1], th, n, K, (unsigned long long)best, (unsigned long long)bits);
}
