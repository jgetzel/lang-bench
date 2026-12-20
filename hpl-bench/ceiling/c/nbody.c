#include "common.h"

typedef struct { double x, y, z, vx, vy, vz, mass; } Body;

static const double PI = 3.141592653589793, DPY = 365.24;

static inline Body get(lean_object* bs, size_t i) {
  if (__builtin_expect(i >= arr_size(bs), 0)) oob();
  return ((Body*)arr_data(bs))[i];
}
static inline lean_object* set(lean_object* bs, size_t i, Body b) {
  if (__builtin_expect(i >= arr_size(bs), 0)) oob();
  bs = arr_excl(bs);
  ((Body*)arr_data(bs))[i] = b;
  return bs;
}

static lean_object* init_bodies(void) {
  double sm = 4 * PI * PI;
  Body b[5] = {
    {0, 0, 0, 0, 0, 0, sm},
    {4.84143144246472090e+00, -1.16032004402742839e+00, -1.03622044471123109e-01,
     1.66007664274403694e-03*DPY, 7.69901118419740425e-03*DPY, -6.90460016972063023e-05*DPY, 9.54791938424326609e-04*sm},
    {8.34336671824457987e+00, 4.12479856412430479e+00, -4.03523417114321381e-01,
     -2.76742510726862411e-03*DPY, 4.99852801234917238e-03*DPY, 2.30417297573763929e-05*DPY, 2.85885980666130812e-04*sm},
    {1.28943695621391310e+01, -1.51111514016986312e+01, -2.23307578892655734e-01,
     2.96460137564761618e-03*DPY, 2.37847173959480950e-03*DPY, -2.96589568540237556e-05*DPY, 4.36624404335156298e-05*sm},
    {1.53796971148509165e+01, -2.59193146099879641e+01, 1.79258772950371181e-01,
     2.68067772490389322e-03*DPY, 1.62824170038242295e-03*DPY, -9.51592254519715870e-05*DPY, 5.15138902046611451e-05*sm}};
  lean_object* a = arr_alloc(sizeof(Body), 5);
  memcpy(arr_data(a), b, sizeof b);
  return a;
}

static lean_object* offset_momentum(lean_object* bs) {
  double px = 0, py = 0, pz = 0, sm = 4 * PI * PI;
  for (size_t i = 0, n = arr_size(bs); i < n; i++) {
    Body b = ((Body*)arr_data(bs))[i];
    px = px + b.vx * b.mass; py = py + b.vy * b.mass; pz = pz + b.vz * b.mass;
  }
  Body s = get(bs, 0);
  s.vx = -px / sm; s.vy = -py / sm; s.vz = -pz / sm;
  return set(bs, 0, s);
}

static lean_object* advance(lean_object* bs, double dt) {
  size_t n = arr_size(bs);
  for (size_t i = 0; i < n; i++)
    for (size_t j = i + 1; j < n; j++) {
      Body bi = get(bs, i), bj = get(bs, j);
      double dx = bi.x - bj.x, dy = bi.y - bj.y, dz = bi.z - bj.z;
      double d2 = dx*dx + dy*dy + dz*dz;
      double mag = dt / (d2 * sqrt(d2));
      Body ni = bi, nj = bj;
      ni.vx = bi.vx - dx * bj.mass * mag; ni.vy = bi.vy - dy * bj.mass * mag; ni.vz = bi.vz - dz * bj.mass * mag;
      bs = set(bs, i, ni);
      nj.vx = bj.vx + dx * bi.mass * mag; nj.vy = bj.vy + dy * bi.mass * mag; nj.vz = bj.vz + dz * bi.mass * mag;
      bs = set(bs, j, nj);
    }
  for (size_t i = 0; i < n; i++) {
    Body b = get(bs, i);
    b.x = b.x + dt * b.vx; b.y = b.y + dt * b.vy; b.z = b.z + dt * b.vz;
    bs = set(bs, i, b);
  }
  return bs;
}

static double energy(lean_object* bs) {
  double e = 0;
  size_t n = arr_size(bs);
  for (size_t i = 0; i < n; i++) {
    Body b = get(bs, i);
    e = e + 0.5 * b.mass * (b.vx*b.vx + b.vy*b.vy + b.vz*b.vz);
    for (size_t j = i + 1; j < n; j++) {
      Body c = get(bs, j);
      double dx = b.x - c.x, dy = b.y - c.y, dz = b.z - c.z;
      e = e - b.mass * c.mass / sqrt(dx*dx + dy*dy + dz*dz);
    }
  }
  return e;
}

int main(int argc, char** argv) {
  uint64_t n = arg_n(argc, argv, 5000000);
  uint64_t t0 = now_ns();
  lean_object* bs = offset_momentum(init_bodies());
  for (uint64_t k = 0; k < n; k++) bs = advance(bs, 0.01);
  double e = energy(bs);
  uint64_t t1 = now_ns();
  uint64_t bits; memcpy(&bits, &e, 8);
  printf("%llu %llu\n", (unsigned long long)bits, (unsigned long long)(t1 - t0));
  return 0;
}
