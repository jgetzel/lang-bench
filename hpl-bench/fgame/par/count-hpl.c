#include <stdio.h>
#include <stdlib.h>
#include <time.h>
extern void *__real_malloc(size_t);
extern int __real_clock_gettime(clockid_t, struct timespec *);
static unsigned long allocs, clocks, f0_allocs;
#define MAXF 100000
static unsigned long fr[MAXF];
void *__wrap_malloc(size_t n) { __atomic_fetch_add(&allocs, 1, __ATOMIC_RELAXED); return __real_malloc(n); }
int __wrap_clock_gettime(clockid_t c, struct timespec *t) {
  if (c != CLOCK_MONOTONIC) return __real_clock_gettime(c, t);
  clocks++;
  unsigned long a = __atomic_load_n(&allocs, __ATOMIC_RELAXED);
  if (clocks >= 2 && clocks % 2 == 1) { unsigned long f = (clocks - 3) / 2; if (f < MAXF) fr[f] = a - f0_allocs; }
  if (clocks >= 2 && clocks % 2 == 0) f0_allocs = a;
  return __real_clock_gettime(c, t);
}
__attribute__((destructor)) static void report(void) {
  fprintf(stderr, "game allocs total %lu\n", allocs);
  unsigned long n = clocks >= 3 ? (clocks - 2) / 2 : 0; if (n > MAXF) n = MAXF;
  for (unsigned long f = 0; f < n; f++) fprintf(stderr, "game frame f=%lu ns=0 allocs=%lu frees=0 cascade_max=0 cascade_ns=0 rss_kb=0\n", f, fr[f]);
}
