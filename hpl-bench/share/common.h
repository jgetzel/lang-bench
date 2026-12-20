#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef MI
#include <mimalloc.h>
#define malloc mi_malloc
#define calloc mi_calloc
#define free mi_free
#endif
typedef uint64_t u64;
static inline u64 nxt(u64 s) { return s * 6364136223846793005ull + 1442695040888963407ull; }
static inline u64 fnv(u64 h, u64 v) { return (h ^ v) * 1099511628211ull; }
