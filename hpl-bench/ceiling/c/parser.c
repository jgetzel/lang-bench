#include "common.h"

typedef struct { uint64_t fst, snd; } Pair;

static Pair parse(lean_object* buf) {
  uint64_t sum = 0, cur = 0, lines = 0;
  const uint8_t* p = lean_sarray_cptr(buf);
  for (size_t i = 0, n = lean_sarray_size(buf); i < n; i++) {
    uint8_t c = p[i];
    if (c >= 48 && c <= 57) cur = cur * 10 + (uint64_t)(uint8_t)(c - 48);
    else {
      sum = sum + cur;
      cur = 0;
      if (c == 10) lines = lines + 1;
    }
  }
  return (Pair){sum + cur, lines};
}

int main(int argc, char** argv) {
  uint64_t n = arg_n(argc, argv, 10000000);
  lean_object* buf = lean_alloc_sarray(1, 0, n * 10);
  uint64_t s = n + 1;
  for (uint64_t i = 0; i < n; i++) {
    s = LCG(s);
    uint64_t v = (s >> 16) % 100000000;
    uint8_t digits[24]; int nd = 0;
    do { digits[nd++] = 48 + (uint8_t)(v % 10); v /= 10; } while (v != 0);
    while (nd) buf = lean_byte_array_push(buf, digits[--nd]);
    buf = lean_byte_array_push(buf, i % 4 == 3 ? 10 : 32);
  }
  uint64_t t0 = now_ns();
  Pair r = parse(buf);
  uint64_t t1 = now_ns();
  printf("%llu %llu\n", (unsigned long long)(r.fst * 1000003 + r.snd), (unsigned long long)(t1 - t0));
  return 0;
}
