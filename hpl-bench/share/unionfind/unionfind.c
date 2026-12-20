#include "../common.h"
typedef struct Node { struct Node* parent; } Node;
static size_t V;
static size_t findI(size_t* p, size_t x) { if (p[x] == x) return x; size_t r = findI(p, p[x]); p[x] = r; return r; }
static size_t rootI(const size_t* p, size_t x) { while (p[x] != x) x = p[x]; return x; }
static Node* findP(Node* x) { if (x->parent == x) return x; Node* r = findP(x->parent); x->parent = r; return r; }
static Node* rootP(Node* x) { while (x->parent != x) x = x->parent; return x; }
int main(int argc, char** argv) {
  if (argc < 4) { fprintf(stderr, "usage: unionfind MODE K E\n"); return 2; }
  int ptr = !strcmp(argv[1], "ptr");
  size_t k = strtoul(argv[2], 0, 10), E = strtoul(argv[3], 0, 10);
  V = (size_t)1 << k; u64 mask = V - 1;
  size_t *p = malloc(V * sizeof(size_t)), *snap = malloc(V * sizeof(size_t));
  Node *np = malloc(V * sizeof(Node)), *nsnap = malloc(V * sizeof(Node));
  for (size_t i = 0; i < V; i++) { p[i] = i; np[i].parent = np + i; }
  u64 s = 99, sum = 0, cnt = 0;
  for (size_t j = 0; j < E; j++) {
    s = nxt(s); size_t u = (s >> 33) & mask; s = nxt(s); size_t v = (s >> 33) & mask;
    int merged;
    if (ptr) { Node *ru = findP(np + u), *rv = findP(np + v); merged = ru != rv; if (merged) ru->parent = rv; }
    else { size_t ru = findI(p, u), rv = findI(p, v); merged = ru != rv; if (merged) p[ru] = rv; }
    if (merged) {
      cnt++; sum += j;
      if (cnt == V / 2) {
        if (ptr) for (size_t i = 0; i < V; i++) nsnap[i].parent = nsnap + (np[i].parent - np);
        else memcpy(snap, p, V * sizeof(size_t));
      }
    }
  }
  u64 acc = fnv(fnv(0, sum), cnt);
  for (size_t q = 0; q < V; q++) {
    s = nxt(s); size_t a = (s >> 33) & mask; s = nxt(s); size_t b = (s >> 33) & mask;
    if (ptr) { acc = fnv(acc, rootP(nsnap + a) == rootP(nsnap + b)); acc = fnv(acc, rootP(np + a) == rootP(np + b)); }
    else { acc = fnv(acc, rootI(snap, a) == rootI(snap, b)); acc = fnv(acc, rootI(p, a) == rootI(p, b)); }
  }
  printf("%llu\n", (unsigned long long)acc);
  free(p); free(snap); free(np); free(nsnap);
  return 0;
}
