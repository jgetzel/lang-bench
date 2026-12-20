#include "common.h"

static lean_object* K;
static const uint32_t KV[64] = {
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2};

static inline uint32_t rotr(uint32_t x, uint32_t n) { return (x >> n) | (x << (32 - n)); }
static inline uint32_t get32(lean_object* a, size_t i) {
  if (__builtin_expect(i >= arr_size(a), 0)) oob();
  return ((uint32_t*)arr_data(a))[i];
}
static inline lean_object* set32(lean_object* a, size_t i, uint32_t v) {
  if (__builtin_expect(i >= arr_size(a), 0)) oob();
  a = arr_excl(a);
  ((uint32_t*)arr_data(a))[i] = v;
  return a;
}
static inline uint32_t getb(lean_object* a, size_t i) {
  if (__builtin_expect(i >= arr_size(a), 0)) oob();
  return lean_sarray_cptr(a)[i];
}

static lean_object* compress(lean_object* h, lean_object* data, size_t off) {
  lean_object* w = arr_alloc(4, 64);
  memset(arr_data(w), 0, 64 * 4);
  for (size_t i = 0; i < 16; i++) {
    size_t b = off + 4 * i;
    w = set32(w, i, (getb(data, b) << 24) | (getb(data, b + 1) << 16) | (getb(data, b + 2) << 8) | getb(data, b + 3));
  }
  for (size_t i = 16; i < 64; i++) {
    uint32_t s0 = rotr(get32(w, i - 15), 7) ^ rotr(get32(w, i - 15), 18) ^ (get32(w, i - 15) >> 3);
    uint32_t s1 = rotr(get32(w, i - 2), 17) ^ rotr(get32(w, i - 2), 19) ^ (get32(w, i - 2) >> 10);
    w = set32(w, i, get32(w, i - 16) + s0 + get32(w, i - 7) + s1);
  }
  uint32_t a = get32(h, 0), b = get32(h, 1), c = get32(h, 2), d = get32(h, 3);
  uint32_t e = get32(h, 4), f = get32(h, 5), g = get32(h, 6), hh = get32(h, 7);
  for (size_t i = 0; i < 64; i++) {
    uint32_t S1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
    uint32_t ch = (e & f) ^ (~e & g);
    uint32_t t1 = hh + S1 + ch + get32(K, i) + get32(w, i);
    uint32_t S0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
    uint32_t maj = (a & b) ^ (a & c) ^ (b & c);
    uint32_t t2 = S0 + maj;
    hh = g; g = f; f = e; e = d + t1; d = c; c = b; b = a; a = t1 + t2;
  }
  lean_object* r = arr_alloc(4, 8);
  uint32_t* rp = (uint32_t*)arr_data(r);
  rp[0] = get32(h, 0) + a; rp[1] = get32(h, 1) + b; rp[2] = get32(h, 2) + c; rp[3] = get32(h, 3) + d;
  rp[4] = get32(h, 4) + e; rp[5] = get32(h, 5) + f; rp[6] = get32(h, 6) + g; rp[7] = get32(h, 7) + hh;
  lean_dec_ref(w);
  return r;
}

static uint64_t sha256(lean_object* msg) {
  lean_object* h = arr_alloc(4, 8);
  static const uint32_t H0[8] = {0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19};
  memcpy(arr_data(h), H0, sizeof H0);
  size_t sz = lean_sarray_size(msg), full = sz / 64;
  for (size_t blk = 0; blk < full; blk++) {
    lean_object* h2 = compress(h, msg, blk * 64);
    lean_dec_ref(h);
    h = h2;
  }
  lean_object* tail = lean_alloc_sarray(1, 0, 128);
  for (size_t i = full * 64; i < sz; i++) tail = lean_byte_array_push(tail, lean_sarray_cptr(msg)[i]);
  tail = lean_byte_array_push(tail, 0x80);
  while (lean_sarray_size(tail) % 64 != 56) tail = lean_byte_array_push(tail, 0);
  uint64_t bits = (uint64_t)sz * 8;
  for (size_t i = 0; i < 8; i++) tail = lean_byte_array_push(tail, (uint8_t)(bits >> (8 * (7 - i))));
  for (size_t blk = 0; blk < lean_sarray_size(tail) / 64; blk++) {
    lean_object* h2 = compress(h, tail, blk * 64);
    lean_dec_ref(h);
    h = h2;
  }
  lean_dec_ref(tail);
  uint64_t r = ((uint64_t)get32(h, 0) << 32) | get32(h, 1);
  lean_dec_ref(h);
  return r;
}

int main(int argc, char** argv) {
  K = arr_alloc(4, 64);
  memcpy(arr_data(K), KV, sizeof KV);
  lean_object* abc = lean_alloc_sarray(1, 3, 3);
  memcpy(lean_sarray_cptr(abc), "abc", 3);
  if ((sha256(abc) >> 32) != 0xba7816bf) { fprintf(stderr, "self-check failed\n"); return 1; }
  uint64_t n = arg_n(argc, argv, 16777216);
  lean_object* buf = lean_alloc_sarray(1, 0, n);
  uint64_t s = n + 1;
  for (uint64_t i = 0; i < n; i++) { s = LCG(s); buf = lean_byte_array_push(buf, (uint8_t)(s >> 56)); }
  uint64_t t0 = now_ns();
  uint64_t r = sha256(buf);
  uint64_t t1 = now_ns();
  printf("%llu %llu\n", (unsigned long long)r, (unsigned long long)(t1 - t0));
  return 0;
}
