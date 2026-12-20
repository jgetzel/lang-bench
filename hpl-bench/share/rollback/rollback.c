#include "../common.h"
typedef struct { u64 x, y, vx, vy; } Ent;
static void step(u64 f, Ent* w, size_t n) {
  for (size_t i = 0; i < n; i++) {
    u64 vx = (w[i].vx * 5 + w[i].x + f) & 63, vy = (w[i].vy * 3 + w[i].y + f * 7) & 63;
    w[i].x = (w[i].x + vx) & 1023; w[i].y = (w[i].y + vy) & 1023; w[i].vx = vx; w[i].vy = vy;
  }
}
static u64 hashw(const Ent* w, size_t n) {
  u64 h = 14695981039346656037ull;
  for (size_t i = 0; i < n; i++) h = fnv(fnv(fnv(fnv(h, w[i].x), w[i].y), w[i].vx), w[i].vy);
  return h;
}
int main(int argc, char** argv) {
  if (argc < 4) { fprintf(stderr, "usage: rollback MODE N F\n"); return 2; }
  size_t n = strtoul(argv[2], 0, 10), F = strtoul(argv[3], 0, 10);
  Ent* w = malloc(n * sizeof(Ent)); Ent* hist = malloc(8 * n * sizeof(Ent)); Ent* r = malloc(n * sizeof(Ent));
  u64 s = 12345;
  for (size_t i = 0; i < n; i++) {
    s = nxt(s); w[i].x = (s >> 33) & 1023; s = nxt(s); w[i].y = (s >> 33) & 1023;
    s = nxt(s); w[i].vx = (s >> 33) & 63; s = nxt(s); w[i].vy = (s >> 33) & 63;
  }
  for (int k = 0; k < 8; k++) memcpy(hist + k * n, w, n * sizeof(Ent));
  u64 acc = 0;
  for (size_t f = 0; f < F; f++) {
    step(f, w, n);
    memcpy(hist + (f % 8) * n, w, n * sizeof(Ent));
    if (f % 16 == 15) {
      memcpy(r, hist + ((f + 1) % 8) * n, n * sizeof(Ent));
      for (size_t g = f - 6; g <= f; g++) step(g, r, n);
      acc = fnv(acc, hashw(r, n));
    }
  }
  printf("%llu\n", (unsigned long long)fnv(acc, hashw(w, n)));
  free(w); free(hist); free(r);
  return 0;
}
