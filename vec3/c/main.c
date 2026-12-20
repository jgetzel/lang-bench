/* vec3: the particle kernel of ../lean/Main.lean (spec) in plain C: a 3-vector is a struct of three doubles passed by value,
   a particle a struct of two, the particles an array updated in place. Same operations in the same order. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <math.h>

typedef struct { double e[3]; } v3;
typedef struct { v3 pos, vel; } particle;

static v3 add(v3 a, v3 b) { v3 r; for (int i = 0; i < 3; i++) r.e[i] = a.e[i] + b.e[i]; return r; }
static v3 scale(double s, v3 a) { v3 r; for (int i = 0; i < 3; i++) r.e[i] = s * a.e[i]; return r; }
static double dot(v3 a, v3 b) { return a.e[0] * b.e[0] + a.e[1] * b.e[1] + a.e[2] * b.e[2]; }

static v3 accel(v3 p) {
  double r2 = dot(p, p) + 0.01;
  return scale(-1.0 / (r2 * sqrt(r2)), p);
}

static particle step(double dt, particle q) {
  v3 v = add(q.vel, scale(dt, accel(q.pos)));
  particle r = { add(q.pos, scale(dt, v)), v };
  return r;
}

static uint64_t bits(double x) { uint64_t u; memcpy(&u, &x, 8); return u; }
static double sum3(double s, v3 a) { return s + a.e[0] + a.e[1] + a.e[2]; }

int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 100;
  enum { K = 1000 };
  static particle ps[K];
  for (int i = 0; i < K; i++) {
    double x = (double)(i % 17) - 8.0, y = (double)(i % 13) - 5.5, z = (double)(i % 11) * 0.25 + 1.0;
    ps[i] = (particle){ {{x, y, z}}, {{y * 0.1, x * -0.1, 0.05}} };
  }
  for (long s = 0; s < n; s++)
    for (int i = 0; i < K; i++) ps[i] = step(0.001, ps[i]);
  double sp = 0.0, sv = 0.0;
  for (int i = 0; i < K; i++) sp = sum3(sp, ps[i].pos);
  for (int i = 0; i < K; i++) sv = sum3(sv, ps[i].vel);
  printf("%llu %llu\n", (unsigned long long)bits(sp), (unsigned long long)bits(sv));
  return 0;
}
