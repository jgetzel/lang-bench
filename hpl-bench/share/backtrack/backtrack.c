#include "../common.h"
static const char* puzzles[2] = {"530070000600195000098000060800060003400803001700020006060000280000419005000080079", "800000000003600000070090200050007000000045700000100030001000068008500010090000400"};
static const int mults[6] = {1, 2, 4, 5, 7, 8};
static unsigned char b[81];
static u64 nodes;
static int ok(int i, int d) {
  int r = i / 9, c = i % 9;
  for (int k = 0; k < 9; k++) if (b[r * 9 + k] == d || b[k * 9 + c] == d) return 0;
  int br = r / 3 * 3, bc = c / 3 * 3;
  for (int k = 0; k < 9; k++) if (b[(br + k / 3) * 9 + bc + k % 3] == d) return 0;
  return 1;
}
static int solve(void) {
  int i = 0;
  while (i < 81 && b[i]) i++;
  if (i == 81) return 1;
  nodes++;
  for (int d = 1; d <= 9; d++) if (ok(i, d)) { b[i] = d; if (solve()) return 1; b[i] = 0; }
  return 0;
}
int main(int argc, char** argv) {
  if (argc < 3) { fprintf(stderr, "usage: backtrack MODE REPS\n"); return 2; }
  size_t reps = strtoul(argv[2], 0, 10);
  u64 acc = 0;
  unsigned char* hold = malloc(81);
  for (size_t rep = 0; rep < reps; rep++) for (int p = 0; p < 2; p++) {
    for (int i = 0; i < 81; i++) { int d = puzzles[p][i] - '0'; b[i] = d ? ((d - 1) * mults[rep % 6] + rep) % 9 + 1 : 0; }
    nodes = 0;
    int s = solve();
    acc = fnv(acc, nodes);
    if (s) for (int i = 0; i < 81; i++) acc = fnv(acc, b[i]); else acc = fnv(acc, 0);
  }
  printf("%llu\n", (unsigned long long)acc);
  free(hold);
  return 0;
}
