#include <lean/lean.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
static inline uint64_t now_ns(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return (uint64_t)t.tv_sec * 1000000000ull + t.tv_nsec; }
static lean_object* obj; static size_t iters;
static void* thr(void* p) { lean_object* o = obj; for (size_t i = 0; i < iters; i++) { lean_inc_ref(o); lean_dec_ref(o); __asm__ volatile("" ::: "memory"); } return 0; }
static double go(int T) {
  pthread_t th[64]; uint64_t t0 = now_ns();
  for (int t = 0; t < T; t++) pthread_create(&th[t], 0, thr, 0);
  for (int t = 0; t < T; t++) pthread_join(th[t], 0);
  return (double)(now_ns() - t0) / iters;
}
int main(int argc, char** argv) {
  int T = atoi(argv[1]); iters = argc > 2 ? strtoull(argv[2], 0, 10) : 20000000;
  obj = lean_alloc_sarray(8, 1, 1); printf("st1 %.2f\n", go(1));
  lean_mark_mt(obj); printf("mt1 %.2f\n", go(1)); printf("mt%d %.2f\n", T, go(T));
  return 0;
}
