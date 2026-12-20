#include "../common.h"
typedef struct Node { u64 loc, world; struct Node* kid[4]; } Node;
static u64 loc0(u64 i) { return (i * 2654435761ull) & 1023; }
static void refresh(Node* n, u64 pw) { n->world = pw + n->loc; for (int j = 0; j < 4; j++) if (n->kid[j]) refresh(n->kid[j], n->world); }
int main(int argc, char** argv) {
  if (argc < 4) { fprintf(stderr, "usage: scenegraph MODE L F\n"); return 2; }
  int ptr = !strcmp(argv[1], "ptr");
  size_t L = strtoul(argv[2], 0, 10), F = strtoul(argv[3], 0, 10), N = 1;
  for (size_t l = 1, w = 1; l < L; l++) { w *= 4; N += w; }
  u64 *loc = malloc(N * 8), *wor = malloc(N * 8); Node* nodes = malloc(N * sizeof(Node));
  for (size_t i = 0; i < N; i++) {
    loc[i] = loc0(i); wor[i] = 0; nodes[i].loc = loc0(i); nodes[i].world = 0;
    for (int j = 0; j < 4; j++) nodes[i].kid[j] = 4 * i + 1 + j < N ? nodes + 4 * i + 1 + j : 0;
  }
  u64 s = 7, acc = 0;
  for (size_t f = 0; f < F; f++) {
    for (int u = 0; u < 64; u++) {
      s = nxt(s); size_t id = (s >> 33) % N;
      if (ptr) nodes[id].loc = (nodes[id].loc + f + 1) & 1023; else loc[id] = (loc[id] + f + 1) & 1023;
    }
    if (ptr) refresh(nodes, 0);
    else { wor[0] = loc[0]; for (size_t i = 1; i < N; i++) wor[i] = wor[(i - 1) / 4] + loc[i]; }
    for (int q = 0; q < 256; q++) { s = nxt(s); size_t id = (s >> 33) % N; acc = fnv(acc, ptr ? nodes[id].world : wor[id]); }
  }
  printf("%llu\n", (unsigned long long)acc);
  free(loc); free(wor); free(nodes);
  return 0;
}
