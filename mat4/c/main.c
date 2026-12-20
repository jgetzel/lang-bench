/* mat4: the chain of ../lean/Main.lean (spec) in plain C: a matrix is a struct of a double[4][4] passed by value. Same
   operations in the same order. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <math.h>

typedef struct { double m[4][4]; } mat;

static mat mul(mat a, mat b) {
  mat r;
  for (int i = 0; i < 4; i++)
    for (int j = 0; j < 4; j++)
      r.m[i][j] = a.m[i][0] * b.m[0][j] + a.m[i][1] * b.m[1][j] + a.m[i][2] * b.m[2][j] + a.m[i][3] * b.m[3][j];
  return r;
}

static mat rot(double c, double s, int p, int q) {
  mat r;
  for (int i = 0; i < 4; i++)
    for (int j = 0; j < 4; j++)
      r.m[i][j] = (i == p && j == p) ? c : (i == q && j == q) ? c : (i == p && j == q) ? -s : (i == q && j == p) ? s
                : (i == j) ? 1.0 : 0.0;
  return r;
}

static mat norm(mat a) {
  double *r = a.m[0];
  double s = 1.0 / sqrt(r[0] * r[0] + r[1] * r[1] + r[2] * r[2] + r[3] * r[3]);
  for (int i = 0; i < 4; i++)
    for (int j = 0; j < 4; j++) a.m[i][j] = a.m[i][j] * s;
  return a;
}

int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 100;
  mat rots[3] = { rot(0.6, 0.8, 0, 1), rot(0.28, 0.96, 1, 2), rot(0.8, 0.6, 2, 3) };
  mat p;
  for (int i = 0; i < 4; i++)
    for (int j = 0; j < 4; j++) p.m[i][j] = (double)(i * 4 + j + 1);
  for (long i = 0; i < n; i++) p = norm(mul(p, rots[i % 3]));
  double s = 0.0;
  for (int i = 0; i < 4; i++)
    for (int j = 0; j < 4; j++) s = s + p.m[i][j];
  uint64_t u; memcpy(&u, &s, 8);
  printf("%llu\n", (unsigned long long)u);
  return 0;
}
