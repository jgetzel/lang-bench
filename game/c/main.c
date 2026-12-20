// Entity simulation ("bunnymark" without drawing): K balls fall, turn at walls, bounce off the tiles with a random kick and
// respawn when they fall out; each step also updates a heat value per ball, sums it, and hashes every position (the stub
// renderer). The ball step, warm, total and render of high-perf-lean's bench/fgame on a generated tile map.
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct { float x, y, vx, vy, t; uint32_t kind; } Ent;  // kind: 0 empty slot, 8 ball

enum { LW = 80, LH = 18 };
static const float T = 32.0f, BS = 6.0f, DT = 1.0f / 120.0f;

static uint32_t rnd(uint32_t r) { r ^= r << 13; r ^= r >> 17; return r ^ (r << 5); }
static float unit(uint32_t r) { return (float)(r >> 8) / 16777216.0f; }  // in [0,1)

// floor with holes, platforms, pillars
static int solid_tile(int c, int r) { return (r >= 16 && c % 20 < 17) || (r == 11 && c % 16 < 5) || (r >= 13 && c % 32 == 30); }

// left and right of the level is solid, above and below is air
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

int main(int argc, char **argv) {
  int k = argc > 1 ? atoi(argv[1]) : 1000, steps = argc > 2 ? atoi(argv[2]) : 100;
  uint8_t tiles[LW * LH];
  for (int r = 0; r < LH; r++) for (int c = 0; c < LW; c++) tiles[r * LW + c] = solid_tile(c, r);
  Ent *balls = calloc(k, sizeof *balls);
  float *heat = calloc(k, sizeof *heat);
  uint32_t rng = 2463534242u;
  uint64_t drawn = 14695981039346656037ull;
  float energy = 0.0f;
  for (int s = 0; s < steps; s++) {
    for (int i = 0; i < k; i++) {  // stress: every ball steps; an empty slot gets a ball
      rng = rnd(rng);
      balls[i] = balls[i].kind == 8 ? ball(tiles, balls[i], rng) : spawn_ball(rng);
    }
    for (int i = 0; i < k; i++) heat[i] = heat[i] * 0.98f + fabsf(balls[i].vy) * DT;  // warm
    energy = 0.0f;
    for (int i = 0; i < k; i++) energy += heat[i];
    for (int i = 0; i < k; i++) drawn = fnv4(fnv4(drawn, bits(balls[i].x)), bits(balls[i].y));  // render
  }
  printf("%llu %u\n", (unsigned long long)drawn, bits(energy));
  free(balls); free(heat);
  return 0;
}
