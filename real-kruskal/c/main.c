#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>

typedef struct { size_t *parent, *size; } uf;

static uf uf_new(size_t n) {
  uf u = { malloc(n * sizeof(size_t)), malloc(n * sizeof(size_t)) };
  for (size_t i = 0; i < n; i++) { u.parent[i] = i; u.size[i] = 1; }
  return u;
}

static size_t uf_find(uf *u, size_t x) {
  size_t p = u->parent[x];
  if (p == x) return x;
  size_t r = uf_find(u, p);
  u->parent[x] = r;
  return r;
}

static int uf_union(uf *u, size_t a, size_t b) {
  size_t ra = uf_find(u, a), rb = uf_find(u, b);
  if (ra == rb) return 0;
  size_t sa = u->size[ra], sb = u->size[rb];
  if (sa < sb) { u->parent[ra] = rb; u->size[rb] = sa + sb; }
  else { u->parent[rb] = ra; u->size[ra] = sa + sb; }
  return 1;
}

typedef struct { size_t u, v, w; } wedge;

static wedge *gen_edges(size_t n, size_t m) {
  uint64_t s = 0x9E3779B97F4A7C15ull;
  wedge *es = malloc(m * sizeof(wedge));
  for (size_t i = 0; i < m; i++) {
    s = s * 6364136223846793005ull + 1442695040888963407ull;
    size_t a = (size_t)(s >> 33) % n;
    s = s * 6364136223846793005ull + 1442695040888963407ull;
    size_t b = (size_t)(s >> 33) % n;
    s = s * 6364136223846793005ull + 1442695040888963407ull;
    size_t w = (size_t)(s >> 40) % 10000;
    es[i] = (wedge){a, b, w};
  }
  return es;
}

static int cmp(const void *pa, const void *pb) {
  const wedge *a = *(const wedge *const *)pa, *b = *(const wedge *const *)pb;
  if (a->w != b->w) return a->w < b->w ? -1 : 1;
  if (a->u != b->u) return a->u < b->u ? -1 : 1;
  if (a->v != b->v) return a->v < b->v ? -1 : 1;
  return 0;
}

static void kruskal(size_t n, const wedge *es, size_t m, size_t *total_out, size_t *used_out) {
  const wedge **sorted = malloc(m * sizeof(wedge *));
  for (size_t i = 0; i < m; i++) sorted[i] = &es[i];
  qsort(sorted, m, sizeof(wedge *), cmp);
  uf u = uf_new(n);
  size_t total = 0, used = 0;
  for (size_t i = 0; i < m; i++) {
    const wedge *e = sorted[i];
    if (uf_union(&u, e->u, e->v)) { total += e->w; used++; }
  }
  free(sorted); free(u.parent); free(u.size);
  *total_out = total; *used_out = used;
}

static size_t component_curve(size_t n, const wedge *es, size_t m, size_t step) {
  uf u = uf_new(n);
  size_t comps = n, acc = 0;
  for (size_t i = 0; i < m; i++) {
    if (uf_union(&u, es[i].u, es[i].v)) comps--;
    if (i % step == 0) acc = (acc * 31 + comps) % 1000000007;
  }
  free(u.parent); free(u.size);
  return acc;
}

int main(int argc, char **argv) {
  size_t n = argc > 1 ? (size_t)atol(argv[1]) : 100000;
  size_t m = n * 4;
  wedge *es = gen_edges(n, m);
  size_t total, used;
  kruskal(n, es, m, &total, &used);
  size_t curve = component_curve(n, es, m, 1000);
  printf("%zu %zu\n", total * 1000003 + used * 31 + curve, used);
  free(es);
  return 0;
}
