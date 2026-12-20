// Entity simulation ("bunnymark" without drawing): see ../c/main.c. Structs in arrays, updated in place.
using System;

struct Ent { public float X, Y, Vx, Vy, T; public uint Kind; } // Kind: 0 empty slot, 8 ball

static class Game {
  const int LW = 80, LH = 18;
  const float T = 32.0f, BS = 6.0f, DT = 1.0f / 120.0f;

  static uint Rnd(uint r) { r ^= r << 13; r ^= r >> 17; return r ^ (r << 5); }
  static float Unit(uint r) => (r >> 8) / 16777216.0f; // in [0,1)

  // floor with holes, platforms, pillars
  static bool SolidTile(int c, int r) => (r >= 16 && c % 20 < 17) || (r == 11 && c % 16 < 5) || (r >= 13 && c % 32 == 30);

  // left and right of the level is solid, above and below is air
  static bool Solid(byte[] tiles, float x, float y) {
    if (x < 0.0f || x >= LW * T) return true;
    if (y < 0.0f || y >= LH * T) return false;
    return tiles[(int)(uint)(y / T) * LW + (int)(uint)(x / T)] == 1;
  }

  static float TileLeft(float v) => MathF.Floor(v / T) * T;

  static Ent SpawnBall(uint r) {
    uint r1 = Rnd(r), r2 = Rnd(r1);
    return new Ent { X = Unit(r) * (LW * T - BS), Y = Unit(r1) * 160.0f, Vx = (Unit(r2) - 0.5f) * 240.0f, Vy = 0.0f, T = Unit(Rnd(r2)), Kind = 8 };
  }

  static Ent Ball(byte[] tiles, Ent e, uint r) {
    float vy = MathF.Min(900.0f, e.Vy + 900.0f * DT);
    float nx = e.X + e.Vx * DT;
    bool hitx = Solid(tiles, e.Vx > 0.0f ? nx + BS : nx, e.Y + BS * 0.5f);
    float x = hitx ? e.X : nx;
    float vx = hitx ? -e.Vx : e.Vx;
    float ny = e.Y + vy * DT;
    if (ny > LH * T) { Ent n = SpawnBall(r); n.T = e.T; return n; }
    if (vy > 0.0f && Solid(tiles, x + BS * 0.5f, ny + BS)) { e.X = x; e.Y = TileLeft(ny + BS) - BS; e.Vx = vx; e.Vy = -(250.0f + Unit(r) * 350.0f); return e; }
    if (vy < 0.0f && Solid(tiles, x + BS * 0.5f, ny)) { e.X = x; e.Vx = vx; e.Vy = 0.0f; return e; }
    e.X = x; e.Y = ny; e.Vx = vx; e.Vy = vy;
    return e;
  }

  static ulong Fnv4(ulong h, uint v) {
    const ulong p = 1099511628211UL;
    unchecked {
      h = (h ^ (v & 255)) * p;
      h = (h ^ (v >> 8 & 255)) * p;
      h = (h ^ (v >> 16 & 255)) * p;
      return (h ^ (v >> 24)) * p;
    }
  }

  static void Main(string[] args) {
    int k = args.Length > 0 ? int.Parse(args[0]) : 1000, steps = args.Length > 1 ? int.Parse(args[1]) : 100;
    var tiles = new byte[LW * LH];
    for (int i = 0; i < tiles.Length; i++) tiles[i] = SolidTile(i % LW, i / LW) ? (byte)1 : (byte)0;
    var balls = new Ent[k];
    var heat = new float[k];
    uint rng = 2463534242;
    ulong drawn = 14695981039346656037UL;
    float energy = 0.0f;
    for (int s = 0; s < steps; s++) {
      for (int i = 0; i < balls.Length; i++) { // stress: every ball steps; an empty slot gets a ball
        rng = Rnd(rng);
        balls[i] = balls[i].Kind == 8 ? Ball(tiles, balls[i], rng) : SpawnBall(rng);
      }
      for (int i = 0; i < heat.Length; i++) heat[i] = heat[i] * 0.98f + MathF.Abs(balls[i].Vy) * DT; // warm
      energy = 0.0f;
      foreach (float h in heat) energy += h;
      foreach (ref readonly Ent e in balls.AsSpan()) // render
        drawn = Fnv4(Fnv4(drawn, BitConverter.SingleToUInt32Bits(e.X)), BitConverter.SingleToUInt32Bits(e.Y));
    }
    Console.WriteLine($"{drawn} {BitConverter.SingleToUInt32Bits(energy)}");
  }
}
