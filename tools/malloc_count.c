// LD_PRELOAD shim for C and Rust binaries: counts malloc, calloc and realloc calls, prints "allocs=N" to stderr at exit.
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdio.h>
#include <stddef.h>
static unsigned long n;
static char boot[4096]; static size_t used;  // dlsym itself may call calloc before the real one is known
void *malloc(size_t s) { static void *(*f)(size_t); if (!f) f = dlsym(RTLD_NEXT, "malloc"); n++; return f(s); }
void *calloc(size_t a, size_t b) {
  static void *(*f)(size_t, size_t); static int busy;
  if (!f) { if (busy) { void *p = boot + used; used += (a * b + 15) & ~15ul; return used <= sizeof boot ? p : 0; } busy = 1; f = dlsym(RTLD_NEXT, "calloc"); busy = 0; }
  n++; return f(a, b);
}
void *realloc(void *p, size_t s) { static void *(*f)(void *, size_t); if (!f) f = dlsym(RTLD_NEXT, "realloc"); n++; return f(p, s); }
__attribute__((destructor)) static void report(void) { fprintf(stderr, "allocs=%lu\n", n); }
