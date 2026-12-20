#include "vp.h"
#define N 5
static const double PI = 3.141592653589793, DPY = 365.24;
static const double INIT[5][7] = {
  {0, 0, 0, 0, 0, 0, 4 * PI * PI},
  {4.84143144246472090e+00, -1.16032004402742839e+00, -1.03622044471123109e-01,
   1.66007664274403694e-03*DPY, 7.69901118419740425e-03*DPY, -6.90460016972063023e-05*DPY, 9.54791938424326609e-04*(4*PI*PI)},
  {8.34336671824457987e+00, 4.12479856412430479e+00, -4.03523417114321381e-01,
   -2.76742510726862411e-03*DPY, 4.99852801234917238e-03*DPY, 2.30417297573763929e-05*DPY, 2.85885980666130812e-04*(4*PI*PI)},
  {1.28943695621391310e+01, -1.51111514016986312e+01, -2.23307578892655734e-01,
   2.96460137564761618e-03*DPY, 2.37847173959480950e-03*DPY, -2.96589568540237556e-05*DPY, 4.36624404335156298e-05*(4*PI*PI)},
  {1.53796971148509165e+01, -2.59193146099879641e+01, 1.79258772950371181e-01,
   2.68067772490389322e-03*DPY, 1.62824170038242295e-03*DPY, -9.51592254519715870e-05*DPY, 5.15138902046611451e-05*(4*PI*PI)}};

#ifndef V_SOA
typedef struct { double x, y, z, vx, vy, vz, mass; } Body;
static inline Body bget(lean_object* bs, size_t i) {
#ifndef V_NOBC
  if (__builtin_expect(i >= arr_size(bs), 0)) oob();
#endif
  return ((Body*)arr_data(bs))[i];
}
static inline lean_object* bset(lean_object* bs, size_t i, Body b) {
#ifndef V_NOBC
  if (__builtin_expect(i >= arr_size(bs), 0)) oob();
#endif
#ifndef V_NORC
  bs = arr_excl(bs);
#endif
  ((Body*)arr_data(bs))[i] = b;
  return bs;
}
static lean_object* init_bodies(void) {
  lean_object* a = arr_alloc(sizeof(Body), 5);
  memcpy(arr_data(a), INIT, sizeof INIT);
  return a;
}
static lean_object* offset_momentum(lean_object* bs) {
  double px = 0, py = 0, pz = 0, sm = 4 * PI * PI;
  for (size_t i = 0, n = arr_size(bs); i < n; i++) {
    Body b = ((Body*)arr_data(bs))[i];
    px = px + b.vx * b.mass; py = py + b.vy * b.mass; pz = pz + b.vz * b.mass;
  }
  Body s = bget(bs, 0);
  s.vx = -px / sm; s.vy = -py / sm; s.vz = -pz / sm;
  return bset(bs, 0, s);
}
NOINL static lean_object* advance(lean_object* R bs, double dt) {
  size_t n = arr_size(bs);
  for (size_t i = 0; i < n; i++)
    for (size_t j = i + 1; j < n; j++) {
      Body bi = bget(bs, i), bj = bget(bs, j);
      double dx = bi.x - bj.x, dy = bi.y - bj.y, dz = bi.z - bj.z;
      double d2 = dx*dx + dy*dy + dz*dz;
      double mag = dt / (d2 * sqrt(d2));
      Body ni = bi, nj = bj;
      ni.vx = bi.vx - dx * bj.mass * mag; ni.vy = bi.vy - dy * bj.mass * mag; ni.vz = bi.vz - dz * bj.mass * mag;
      bs = bset(bs, i, ni);
      nj.vx = bj.vx + dx * bi.mass * mag; nj.vy = bj.vy + dy * bi.mass * mag; nj.vz = bj.vz + dz * bi.mass * mag;
      bs = bset(bs, j, nj);
    }
  for (size_t i = 0; i < n; i++) {
    Body b = bget(bs, i);
    b.x = b.x + dt * b.vx; b.y = b.y + dt * b.vy; b.z = b.z + dt * b.vz;
    bs = bset(bs, i, b);
  }
  return bs;
}
static double energy(lean_object* bs) {
  double e = 0;
  size_t n = arr_size(bs);
  for (size_t i = 0; i < n; i++) {
    Body b = bget(bs, i);
    e = e + 0.5 * b.mass * (b.vx*b.vx + b.vy*b.vy + b.vz*b.vz);
    for (size_t j = i + 1; j < n; j++) {
      Body c = bget(bs, j);
      double dx = b.x - c.x, dy = b.y - c.y, dz = b.z - c.z;
      e = e - b.mass * c.mass / sqrt(dx*dx + dy*dy + dz*dz);
    }
  }
  return e;
}
#else
enum { X, Y, Z, VX, VY, VZ, M };
#define G(k, i) get(bs, (k) * N + (i))
#define S(k, i, v) (bs = set(bs, (k) * N + (i), (v)))
static lean_object* init_bodies(void) {
  lean_object* a = arr_alloc(8, 7 * N);
  double* d = arr_data(a);
  for (int i = 0; i < N; i++) for (int k = 0; k < 7; k++) d[k * N + i] = INIT[i][k];
  return a;
}
static lean_object* offset_momentum(lean_object* bs) {
  double px = 0, py = 0, pz = 0, sm = 4 * PI * PI;
  for (size_t i = 0; i < N; i++) { px = px + G(VX, i) * G(M, i); py = py + G(VY, i) * G(M, i); pz = pz + G(VZ, i) * G(M, i); }
  S(VX, 0, -px / sm); S(VY, 0, -py / sm); S(VZ, 0, -pz / sm);
  return bs;
}
NOINL static lean_object* advance(lean_object* R bs, double dt) {
  for (size_t i = 0; i < N; i++)
    for (size_t j = i + 1; j < N; j++) {
      double dx = G(X, i) - G(X, j), dy = G(Y, i) - G(Y, j), dz = G(Z, i) - G(Z, j);
      double d2 = dx*dx + dy*dy + dz*dz;
      double mag = dt / (d2 * sqrt(d2));
      double mj = G(M, j), mi = G(M, i);
      S(VX, i, G(VX, i) - dx * mj * mag); S(VY, i, G(VY, i) - dy * mj * mag); S(VZ, i, G(VZ, i) - dz * mj * mag);
      S(VX, j, G(VX, j) + dx * mi * mag); S(VY, j, G(VY, j) + dy * mi * mag); S(VZ, j, G(VZ, j) + dz * mi * mag);
    }
  for (size_t i = 0; i < N; i++) {
    S(X, i, G(X, i) + dt * G(VX, i)); S(Y, i, G(Y, i) + dt * G(VY, i)); S(Z, i, G(Z, i) + dt * G(VZ, i));
  }
  return bs;
}
static double energy(lean_object* bs) {
  double e = 0;
  for (size_t i = 0; i < N; i++) {
    e = e + 0.5 * G(M, i) * (G(VX, i)*G(VX, i) + G(VY, i)*G(VY, i) + G(VZ, i)*G(VZ, i));
    for (size_t j = i + 1; j < N; j++) {
      double dx = G(X, i) - G(X, j), dy = G(Y, i) - G(Y, j), dz = G(Z, i) - G(Z, j);
      e = e - G(M, i) * G(M, j) / sqrt(dx*dx + dy*dy + dz*dz);
    }
  }
  return e;
}
#endif
int main(int argc, char** argv) {
  uint64_t n = arg_n(argc, argv, 5000000);
  uint64_t t0 = now_ns();
  lean_object* bs = offset_momentum(init_bodies());
  for (uint64_t k = 0; k < n; k++) bs = advance(bs, 0.01);
  report(energy(bs), t0);
  return 0;
}
