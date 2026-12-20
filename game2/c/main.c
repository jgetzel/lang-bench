// game2: what a real game adds to ../../game, one feature at a time (third argument; rules: ../spec.md). The ball step, systems and
// checksums are those of game/c/main.c; each feature is one more system over a World struct. Plain C: arrays, a node pool, a
// counting-sorted grid, an open-addressing table, function pointers.
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct { float x, y, vx, vy, t; uint32_t kind; } Ent;  // kind: 0 empty slot, 8 ball
enum { LW = 80, LH = 18 };
static const float T = 32.0f, BS = 6.0f, DT = 1.0f / 120.0f;

static uint32_t rnd(uint32_t r) { r ^= r << 13; r ^= r >> 17; return r ^ (r << 5); }
static float unit(uint32_t r) { return (float)(r >> 8) / 16777216.0f; }
static int solid_tile(int c, int r) { return (r >= 16 && c % 20 < 17) || (r == 11 && c % 16 < 5) || (r >= 13 && c % 32 == 30); }
static int solid(const uint8_t *tiles, float x, float y) {
  if (x < 0.0f || x >= LW * T) return 1;
  if (y < 0.0f || y >= LH * T) return 0;
  return tiles[(uint32_t)(y / T) * LW + (uint32_t)(x / T)] == 1;
}
static float tile_left(float v) { return floorf(v / T) * T; }
static Ent spawn_ball(uint32_t r) {
  uint32_t r1 = rnd(r), r2 = rnd(r1);
  return (Ent){unit(r) * (LW * T - BS), unit(r1) * 160.0f, (unit(r2) - 0.5f) * 240.0f, 0.0f, unit(rnd(r2)), 8};
}
static Ent ball(const uint8_t *tiles, Ent e, uint32_t r) {
  float vy = fminf(900.0f, e.vy + 900.0f * DT);
  float nx = e.x + e.vx * DT;
  int hitx = solid(tiles, e.vx > 0.0f ? nx + BS : nx, e.y + BS * 0.5f);
  float x = hitx ? e.x : nx;
  float vx = hitx ? -e.vx : e.vx;
  float ny = e.y + vy * DT;
  if (ny > LH * T) { Ent n = spawn_ball(r); n.t = e.t; return n; }
  if (vy > 0.0f && solid(tiles, x + BS * 0.5f, ny + BS)) { e.x = x; e.y = tile_left(ny + BS) - BS; e.vx = vx; e.vy = -(250.0f + unit(r) * 350.0f); return e; }
  if (vy < 0.0f && solid(tiles, x + BS * 0.5f, ny)) { e.x = x; e.vx = vx; e.vy = 0.0f; return e; }
  e.x = x; e.y = ny; e.vx = vx; e.vy = vy;
  return e;
}
static uint64_t fnv4(uint64_t h, uint32_t v) {
  const uint64_t p = 1099511628211ull;
  h = (h ^ (v & 255)) * p;
  h = (h ^ (v >> 8 & 255)) * p;
  h = (h ^ (v >> 16 & 255)) * p;
  return (h ^ (v >> 24)) * p;
}
static uint32_t bits(float f) { uint32_t u; memcpy(&u, &f, 4); return u; }

typedef struct { float *px, *py, *pz, *vx, *vy, *vz; } Parts;  // structure of arrays
typedef struct { uint32_t key; Ent e; } Slot;                   // key 0: empty (ids are never 0)

typedef struct {
  uint8_t tiles[LW * LH];
  int k;
  Ent *balls, *prev, *crowd, *bots;
  float *heat;
  uint32_t rng, rng2;
  float energy;
  uint64_t drawn, extra;
  uint32_t *pairs; size_t npairs, cappairs;  // pairs as i, j in turn
  uint32_t *ids; Slot *table; size_t tmask;
  Parts parts; int nparts;
  float c;                                    // dispatch: the behaviours' constant
} World;
typedef void (*Sys)(World *);

static void stress(World *w) {
  for (int i = 0; i < w->k; i++) {
    w->rng = rnd(w->rng);
    w->balls[i] = w->balls[i].kind == 8 ? ball(w->tiles, w->balls[i], w->rng) : spawn_ball(w->rng);
  }
}
static void warm(World *w) { for (int i = 0; i < w->k; i++) w->heat[i] = w->heat[i] * 0.98f + fabsf(w->balls[i].vy) * DT; }
static void stats(World *w) { w->energy = 0.0f; for (int i = 0; i < w->k; i++) w->energy += w->heat[i]; }
static void render(World *w) { for (int i = 0; i < w->k; i++) w->drawn = fnv4(fnv4(w->drawn, bits(w->balls[i].x)), bits(w->balls[i].y)); }

// trees: a quadtree rebuilt every frame (node pool, index array partitioned in place)
typedef struct { int child[4]; int lo, n; } QNode;  // child[0] < 0: a leaf over idx[lo, lo + n)
static QNode *pool; static int npool; static uint32_t *qidx, *qtmp;
static int close_(Ent a, Ent b) { float dx = a.x - b.x, dy = a.y - b.y; return dx * dx + dy * dy < BS * BS; }
static int qbuild(const Ent *b, int lo, int n, float x0, float y0, float x1, float y1, int fuel) {
  int id = npool++;
  if (n <= 8 || fuel == 0) { pool[id] = (QNode){{-1, -1, -1, -1}, lo, n}; return id; }
  float mx = (x0 + x1) * 0.5f, my = (y0 + y1) * 0.5f;
  int cnt[5] = {0};
  for (int i = 0; i < n; i++) { Ent e = b[qidx[lo + i]]; cnt[1 + (e.x >= mx) + 2 * (e.y >= my)]++; }
  for (int q = 0; q < 4; q++) cnt[q + 1] += cnt[q];
  int at[4] = {cnt[0], cnt[1], cnt[2], cnt[3]};
  for (int i = 0; i < n; i++) { Ent e = b[qidx[lo + i]]; qtmp[at[(e.x >= mx) + 2 * (e.y >= my)]++] = qidx[lo + i]; }
  memcpy(qidx + lo, qtmp, n * sizeof *qidx);
  int ch[4];
  ch[0] = qbuild(b, lo + cnt[0], cnt[1] - cnt[0], x0, y0, mx, my, fuel - 1);
  ch[1] = qbuild(b, lo + cnt[1], cnt[2] - cnt[1], mx, y0, x1, my, fuel - 1);
  ch[2] = qbuild(b, lo + cnt[2], cnt[3] - cnt[2], x0, my, mx, y1, fuel - 1);
  ch[3] = qbuild(b, lo + cnt[3], cnt[4] - cnt[3], mx, my, x1, y1, fuel - 1);
  pool[id] = (QNode){{ch[0], ch[1], ch[2], ch[3]}, lo, n};
  return id;
}
static uint64_t qcount(const Ent *b, int i, Ent e, int id, float x0, float y0, float x1, float y1) {
  QNode *q = &pool[id];
  if (q->child[0] < 0) {
    uint64_t n = 0;
    for (int m = 0; m < q->n; m++) { uint32_t j = qidx[q->lo + m]; if ((int)j > i && close_(e, b[j])) n++; }
    return n;
  }
  float mx = (x0 + x1) * 0.5f, my = (y0 + y1) * 0.5f;
  int l = e.x - BS < mx, r = e.x + BS >= mx, u = e.y - BS < my, v = e.y + BS >= my;
  return (l && u ? qcount(b, i, e, q->child[0], x0, y0, mx, my) : 0) + (r && u ? qcount(b, i, e, q->child[1], mx, y0, x1, my) : 0) +
         (l && v ? qcount(b, i, e, q->child[2], x0, my, mx, y1) : 0) + (r && v ? qcount(b, i, e, q->child[3], mx, my, x1, y1) : 0);
}
static void trees(World *w) {
  if (!pool) { pool = malloc((6 * (size_t)w->k + 16) * sizeof *pool); qidx = malloc(w->k * sizeof *qidx); qtmp = malloc(w->k * sizeof *qtmp); }
  for (int i = 0; i < w->k; i++) qidx[i] = i;
  npool = 0;
  int root = qbuild(w->balls, 0, w->k, 0.0f, 0.0f, 2560.0f, 640.0f, 10);
  uint64_t c = 0;
  for (int i = 0; i < w->k; i++) c += qcount(w->balls, i, w->balls[i], root, 0.0f, 0.0f, 2560.0f, 640.0f);
  w->extra += c;
}

// pairs: a grid of 16 x 16 cells with a cell of padding all round, counting-sorted every frame; the close pairs go to an array
enum { GW = 162, GH = 42 };
static int cell_of(Ent e) { return ((int)(uint32_t)(e.y / 16.0f) + 1) * GW + (int)(uint32_t)(e.x / 16.0f) + 1; }
static void find_pairs(World *w) {
  static int start[GW * GH + 1]; static uint32_t *order;
  if (!order) order = malloc(w->k * sizeof *order);
  memset(start, 0, sizeof start);
  for (int i = 0; i < w->k; i++) start[cell_of(w->balls[i]) + 1]++;
  for (int c = 0; c < GW * GH; c++) start[c + 1] += start[c];
  static int fill[GW * GH]; memcpy(fill, start, sizeof fill);
  for (int i = 0; i < w->k; i++) order[fill[cell_of(w->balls[i])]++] = i;
  w->npairs = 0;
  for (int i = 0; i < w->k; i++) {
    Ent e = w->balls[i]; int c = cell_of(e);
    for (int dy = 0; dy < 3; dy++) for (int dx = 0; dx < 3; dx++) {
      int cc = c + dy * GW + dx - GW - 1;
      for (int m = start[cc]; m < start[cc + 1]; m++) {
        uint32_t j = order[m];
        if ((int)j > i && close_(e, w->balls[j])) {
          if (w->npairs == w->cappairs) { w->cappairs = w->cappairs ? 2 * w->cappairs : 1024; w->pairs = realloc(w->pairs, 2 * w->cappairs * sizeof *w->pairs); }
          w->pairs[2 * w->npairs] = i; w->pairs[2 * w->npairs + 1] = j; w->npairs++;
        }
      }
    }
  }
}
static void resolve(World *w) {
  uint64_t s = w->extra;
  for (size_t p = 0; p < w->npairs; p++) s += (uint64_t)w->pairs[2 * p] * 31 + w->pairs[2 * p + 1] + 1;
  w->extra = s;
}

// churn: one in 16 of a second population dies each step (compacted in place) and as many are created
static void churn(World *w) {
  uint32_t r = w->rng2; int out = 0, dead = 0; uint64_t s = 0;
  for (int i = 0; i < w->k; i++) {
    r = rnd(r);
    if (rnd(r) % 16 == 0) dead++;
    else w->crowd[out++] = ball(w->tiles, w->crowd[i], r);
  }
  for (int d = 0; d < dead; d++) { r = rnd(r); Ent e = spawn_ball(r); s += bits(e.x); w->crowd[out++] = e; }
  w->rng2 = r; w->extra += s + dead;
}

// hashmap: entities by id in an open-addressing table (linear probing, power-of-two size, multiplicative hash)
static uint32_t id_of(int i) { return rnd(rnd((uint32_t)i + 1)); }
static Slot *find(World *w, uint32_t id) {
  size_t h = (uint32_t)(id * 2654435761u) & w->tmask;
  while (w->table[h].key != 0 && w->table[h].key != id) h = (h + 1) & w->tmask;
  return &w->table[h];
}
static void lookups(World *w) {
  uint32_t r = w->rng2; uint64_t s = 0; int n = w->k;
  for (int i = 0; i < n; i++) {
    r = rnd(r);
    Slot *o = find(w, w->ids[((size_t)i * 17 + 3) % n]);
    if (o->key) s += bits(o->e.x);
    Slot *m = find(w, w->ids[i]);
    if (m->key) m->e = m->e.kind == 8 ? ball(w->tiles, m->e, r) : spawn_ball(r);
  }
  w->rng2 = r; w->extra += s;
}

// interp: the previous balls are kept (two buffers, swapped); the stub renderer also hashes the halfway positions
static void interp(World *w) {
  uint64_t h = w->extra;
  for (int i = 0; i < w->k; i++) h = fnv4(fnv4(h, bits((w->prev[i].x + w->balls[i].x) * 0.5f)), bits((w->prev[i].y + w->balls[i].y) * 0.5f));
  w->extra = h;
}
static void stress_interp(World *w) {
  Ent *t = w->prev; w->prev = w->balls; w->balls = t;  // balls is the old prev buffer, overwritten from prev
  for (int i = 0; i < w->k; i++) {
    w->rng = rnd(w->rng);
    w->balls[i] = w->prev[i].kind == 8 ? ball(w->tiles, w->prev[i], w->rng) : spawn_ball(w->rng);
  }
}

// simd: particles in structure-of-arrays form, one plain loop
static void particles(World *w) {
  Parts p = w->parts;
  for (int i = 0; i < w->nparts; i++) {
    float vy = p.vy[i] - 9.75f * DT;
    float py = p.py[i] + vy * DT;
    p.px[i] = p.px[i] + p.vx[i] * DT;
    p.pz[i] = p.pz[i] + p.vz[i] * DT;
    p.py[i] = py < 0.0f ? -py : py;
    p.vy[i] = py < 0.0f ? -vy * 0.5f : vy;
  }
}

// dispatch: the bots' behaviours are function pointers called through a table, the systems are picked from the arguments
typedef Ent (*Beh)(Ent, float);
static Ent beh_drift(Ent e, float c) { float x = e.x + e.vx * DT * c; e.x = x >= 2560.0f ? x - 2560.0f : x < 0.0f ? x + 2560.0f : x; return e; }
static Ent beh_fall(Ent e, float c) { (void)c; float vy = e.vy + 9.75f * DT, y = e.y + vy * DT; if (y > 576.0f) { e.y = 0.0f; e.vy = 0.0f; } else { e.y = y; e.vy = vy; } return e; }
static Ent beh_orbit(Ent e, float c) { float vx = e.vx - e.vy * c * DT; e.vy = e.vy + e.vx * c * DT; e.vx = vx; e.x = e.x + vx * DT; return e; }
static Ent beh_idle(Ent e, float c) { (void)c; return e; }
static const Beh behaviours[4] = {beh_drift, beh_fall, beh_orbit, beh_idle};
static void behave(World *w) {
  uint64_t s = w->extra;
  for (int i = 0; i < 4 * w->k; i++) { w->bots[i] = behaviours[w->bots[i].kind](w->bots[i], w->c); s += bits(w->bots[i].x); }
  w->extra = s;
}

static uint64_t part_sum(const Parts *p, int n) {
  uint64_t s = 0;
  for (int i = 0; i < n; i++) s += (uint64_t)bits(p->px[i]) + bits(p->py[i]) + bits(p->pz[i]) + bits(p->vx[i]) + bits(p->vy[i]) + bits(p->vz[i]);
  return s;
}

int main(int argc, char **argv) {
  int k = argc > 1 ? atoi(argv[1]) : 1000, steps = argc > 2 ? atoi(argv[2]) : 100;
  const char *feat = argc > 3 ? argv[3] : "base";
  World *w = calloc(1, sizeof *w);
  for (int r = 0; r < LH; r++) for (int c = 0; c < LW; c++) w->tiles[r * LW + c] = solid_tile(c, r);
  w->k = k; w->balls = calloc(k, sizeof(Ent)); w->heat = calloc(k, sizeof(float));
  w->rng = 2463534242u; w->rng2 = 88172645u; w->drawn = 14695981039346656037ull;
  Sys list[16]; int n = 0;
  int simd = !strcmp(feat, "simd");
  if (!strcmp(feat, "interp")) w->prev = calloc(k, sizeof(Ent));
  if (!strcmp(feat, "interp")) list[n++] = stress_interp; else list[n++] = stress;
  list[n++] = warm; list[n++] = stats; list[n++] = render;
  if (!strcmp(feat, "trees")) list[n++] = trees;
  else if (!strcmp(feat, "pairs")) { list[n++] = find_pairs; list[n++] = resolve; }
  else if (!strcmp(feat, "churn")) {
    list[n++] = churn; w->crowd = malloc(k * sizeof(Ent));
    for (int i = 0; i < k; i++) { w->rng2 = rnd(w->rng2); w->crowd[i] = spawn_ball(w->rng2); }
  } else if (!strcmp(feat, "hashmap")) {
    list[n++] = lookups;
    size_t sz = 1; while (sz < 2 * (size_t)k) sz *= 2;
    w->tmask = sz - 1; w->table = calloc(sz, sizeof(Slot)); w->ids = malloc(k * sizeof *w->ids);
    for (int i = 0; i < k; i++) { w->rng2 = rnd(w->rng2); w->ids[i] = id_of(i); Slot *s = find(w, w->ids[i]); s->key = w->ids[i]; s->e = spawn_ball(w->rng2); }
  } else if (!strcmp(feat, "interp")) list[n++] = interp;
  else if (simd) {
    list[n++] = particles; int m = w->nparts = 32 * k;
    float **f[6] = {&w->parts.px, &w->parts.py, &w->parts.pz, &w->parts.vx, &w->parts.vy, &w->parts.vz};
    for (int a = 0; a < 6; a++) *f[a] = malloc(m * sizeof(float));
    for (int i = 0; i < m; i++) {
      float v[6];
      for (int a = 0; a < 6; a++) { w->rng2 = rnd(w->rng2); v[a] = unit(w->rng2); }
      w->parts.px[i] = v[0] * 100.0f; w->parts.py[i] = v[1] * 100.0f; w->parts.pz[i] = v[2] * 100.0f;
      w->parts.vx[i] = (v[3] - 0.5f) * 20.0f; w->parts.vy[i] = (v[4] - 0.5f) * 20.0f; w->parts.vz[i] = (v[5] - 0.5f) * 20.0f;
    }
  } else if (!strcmp(feat, "dispatch")) {
    w->c = argc > 5 ? (float)atoi(argv[5]) : 4.0f;
    w->bots = malloc(4 * k * sizeof(Ent));
    for (int i = 0; i < 4 * k; i++) { w->rng2 = rnd(w->rng2); w->bots[i] = spawn_ball(w->rng2); w->bots[i].kind = i % 4; }
    n = 0; char *names = strdup(argc > 4 ? argv[4] : "stress,warm,stats,render,behave");
    for (char *t = strtok(names, ","); t; t = strtok(NULL, ",")) {
      if (!strcmp(t, "stress")) list[n++] = stress; else if (!strcmp(t, "warm")) list[n++] = warm;
      else if (!strcmp(t, "stats")) list[n++] = stats; else if (!strcmp(t, "render")) list[n++] = render;
      else if (!strcmp(t, "behave")) list[n++] = behave; else { fprintf(stderr, "unknown system %s\n", t); return 2; }
    }
  } else if (strcmp(feat, "base") && strcmp(feat, "interp")) { fprintf(stderr, "unknown feature %s\n", feat); return 2; }
  for (int s = 0; s < steps; s++) for (int i = 0; i < n; i++) list[i](w);
  uint64_t extra = simd ? part_sum(&w->parts, w->nparts) : w->extra;
  if (!strcmp(feat, "base")) printf("%llu %u\n", (unsigned long long)w->drawn, bits(w->energy));
  else printf("%llu %u %llu\n", (unsigned long long)w->drawn, bits(w->energy), (unsigned long long)extra);
  return 0;
}
