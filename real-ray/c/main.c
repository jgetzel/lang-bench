#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <math.h>

typedef struct { double x, y, z; } v3;

static v3 add(v3 a, v3 b) { return (v3){a.x + b.x, a.y + b.y, a.z + b.z}; }
static v3 sub(v3 a, v3 b) { return (v3){a.x - b.x, a.y - b.y, a.z - b.z}; }
static v3 scale(double s, v3 a) { return (v3){s * a.x, s * a.y, s * a.z}; }
static double dot(v3 a, v3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static v3 norm(v3 a) { return scale(1.0 / sqrt(dot(a, a)), a); }

static double fmax_(double a, double b) { return a < b ? b : a; }
static double fmin_(double a, double b) { return a < b ? a : b; }

typedef struct { v3 c; double r, albedo; } sphere;

static int hit_sphere(const sphere *s, v3 o, v3 d, double *t_out) {
  v3 oc = sub(o, s->c);
  double b = dot(oc, d);
  double c = dot(oc, oc) - s->r * s->r;
  double disc = b * b - c;
  if (disc < 0.0) return 0;
  double t = -b - sqrt(disc);
  if (t > 1e-4) { *t_out = t; return 1; }
  return 0;
}

static int closest(const sphere *spheres, size_t k, v3 o, v3 d, double *t_out, size_t *idx_out) {
  int found = 0;
  double bt = 0.0;
  size_t bi = 0;
  for (size_t i = 0; i < k; i++) {
    double t;
    if (hit_sphere(&spheres[i], o, d, &t)) {
      if (found && t >= bt) continue;
      found = 1; bt = t; bi = i;
    }
  }
  if (found) { *t_out = bt; *idx_out = bi; }
  return found;
}

static const v3 LIGHT = {5.0, 8.0, -3.0};

static double shade(const sphere *spheres, size_t k, v3 o, v3 d) {
  double t; size_t idx;
  if (!closest(spheres, k, o, d, &t, &idx)) return 0.1 + 0.2 * (d.y + 1.0);
  const sphere *s = &spheres[idx];
  v3 p = add(o, scale(t, d));
  v3 n = norm(sub(p, s->c));
  v3 l = norm(sub(LIGHT, p));
  double t2; size_t idx2;
  double lit = closest(spheres, k, p, l, &t2, &idx2) ? 0.2 : 1.0;
  double diff = fmax_(0.0, dot(n, l));
  return s->albedo * (0.15 + 0.85 * diff * lit);
}

static sphere *scene(size_t k) {
  sphere *a = malloc((k + 1) * sizeof(sphere));
  a[0] = (sphere){{0.0, -1000.0, 0.0}, 999.0, 0.6};
  for (size_t i = 0; i < k; i++) {
    double f = (double)i;
    a[i + 1] = (sphere){{(f - (double)k / 2.0) * 1.3, 0.3 * sin(f * 1.7), 6.0 + cos(f * 0.9) * 2.0},
                        0.5 + 0.2 * sin(f), 0.4 + 0.5 * fabs(sin(f * 2.3))};
  }
  return a;
}

static uint64_t render(size_t w, size_t h, const sphere *spheres, size_t k) {
  uint64_t acc = 1469598103934665603ull;
  v3 o = {0.0, 1.0, -4.0};
  for (size_t j = 0; j < h; j++) {
    for (size_t i = 0; i < w; i++) {
      double u = ((double)i + 0.5) / (double)w * 2.0 - 1.0;
      double v = 1.0 - ((double)j + 0.5) / (double)h * 2.0;
      v3 d = norm((v3){u, v * (double)h / (double)w, 1.5});
      double c = shade(spheres, k, o, d);
      uint8_t q = (uint8_t)floor(255.0 * fmin_(1.0, fmax_(0.0, c)));
      acc = (acc ^ (uint64_t)q) * 1099511628211ull;
    }
  }
  return acc;
}

int main(int argc, char **argv) {
  size_t n = argc > 1 ? (size_t)atol(argv[1]) : 400;
  sphere *sp = scene(24);
  uint64_t h = render(n, n * 3 / 4, sp, 25);
  printf("%llu %zu\n", (unsigned long long)h, n);
  free(sp);
  return 0;
}
