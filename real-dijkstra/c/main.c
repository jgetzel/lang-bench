#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>

typedef struct { size_t to, w; } edge;
typedef struct { edge *data; size_t len, cap; } edges;

static void edges_push(edges *v, edge e) {
  if (v->len == v->cap) {
    v->cap = v->cap ? v->cap * 2 : 4;
    v->data = realloc(v->data, v->cap * sizeof(edge));
  }
  v->data[v->len++] = e;
}

typedef struct { size_t n; edges *adj; } graph;

static uint64_t rng_state;
static uint64_t rng_next(void) {
  rng_state = rng_state * 6364136223846793005ull + 1442695040888963407ull;
  return rng_state >> 33;
}

static graph gen_graph(size_t n, size_t deg, uint64_t seed) {
  graph g = { n, calloc(n, sizeof(edges)) };
  rng_state = seed;
  for (size_t u = 0; u < n; u++) {
    for (size_t i = 0; i < deg; i++) {
      uint64_t a = rng_next();
      uint64_t b = rng_next();
      size_t v = (size_t)a % n;
      size_t w = (size_t)b % 100 + 1;
      edges_push(&g.adj[u], (edge){v, w});
      edges_push(&g.adj[v], (edge){u, w});
    }
  }
  return g;
}

typedef struct { size_t d, v; } item;
typedef struct { item *data; size_t len, cap; } heap;

static void heap_push(heap *h, item x) {
  if (h->len == h->cap) {
    h->cap = h->cap ? h->cap * 2 : 4;
    h->data = realloc(h->data, h->cap * sizeof(item));
  }
  h->data[h->len++] = x;
  size_t i = h->len - 1;
  while (i > 0) {
    size_t p = (i - 1) / 2;
    if (h->data[i].d < h->data[p].d) {
      item t = h->data[i]; h->data[i] = h->data[p]; h->data[p] = t;
      i = p;
    } else break;
  }
}

static int heap_pop(heap *h, item *out) {
  if (h->len == 0) return 0;
  item last = h->data[--h->len];
  if (h->len == 0) { *out = last; return 1; }
  item top = h->data[0];
  h->data[0] = last;
  item *a = h->data;
  size_t n = h->len, i = 0;
  for (;;) {
    size_t l = 2 * i + 1, r = l + 1, m = i;
    if (l < n && a[l].d < a[m].d) m = l;
    if (r < n && a[r].d < a[m].d) m = r;
    if (m == i) break;
    item t = a[i]; a[i] = a[m]; a[m] = t;
    i = m;
  }
  *out = top;
  return 1;
}

#define INF 1000000000ul

static size_t *dijkstra(const graph *g, size_t src) {
  size_t *dist = malloc(g->n * sizeof(size_t));
  for (size_t i = 0; i < g->n; i++) dist[i] = INF;
  dist[src] = 0;
  heap h = {0, 0, 0};
  heap_push(&h, (item){0, src});
  item it;
  while (heap_pop(&h, &it)) {
    size_t d = it.d, u = it.v;
    if (d > dist[u]) continue;
    const edges *es = &g->adj[u];
    for (size_t k = 0; k < es->len; k++) {
      size_t nd = d + es->data[k].w;
      size_t to = es->data[k].to;
      if (nd < dist[to]) { dist[to] = nd; heap_push(&h, (item){nd, to}); }
    }
  }
  free(h.data);
  return dist;
}

int main(int argc, char **argv) {
  size_t n = argc > 1 ? (size_t)atol(argv[1]) : 20000;
  graph g = gen_graph(n, 4, 12345);
  uint64_t h = 1469598103934665603ull;
  size_t reach = 0;
  for (size_t k = 0; k < 8; k++) {
    size_t *d = dijkstra(&g, k * 7919 % n);
    for (size_t i = 0; i < g.n; i++) {
      if (d[i] < INF) { reach++; h = (h ^ (uint64_t)d[i]) * 1099511628211ull; }
    }
    free(d);
  }
  printf("%llu %zu\n", (unsigned long long)h, reach);
  return 0;
}
