#include "common.h"

#define NIL lean_box(0)
typedef struct { size_t size; lean_object* buckets; } Map;

static inline uint64_t key(lean_object* l) { return lean_ctor_get_uint64(l, sizeof(void*)); }
static inline uint64_t val(lean_object* l) { return lean_ctor_get_uint64(l, sizeof(void*) + 8); }
static inline lean_object* mk(lean_object* tail, uint64_t k, uint64_t v) {
  lean_object* o = lean_alloc_ctor(1, 1, 16);
  lean_ctor_set(o, 0, tail);
  lean_ctor_set_uint64(o, sizeof(void*), k);
  lean_ctor_set_uint64(o, sizeof(void*) + 8, v);
  return o;
}
static inline size_t mk_idx(size_t nb, uint64_t k) {
  uint64_t f = k ^ (k >> 32);
  return (size_t)(f ^ (f >> 16)) & (nb - 1);
}

static uint64_t get_d(lean_object* l, uint64_t k, uint64_t d) {
  for (; !lean_is_scalar(l); l = lean_ctor_get(l, 0)) if (key(l) == k) return val(l);
  return d;
}
static int contains(lean_object* l, uint64_t k) {
  for (; !lean_is_scalar(l); l = lean_ctor_get(l, 0)) if (key(l) == k) return 1;
  return 0;
}
static lean_object* replace(lean_object* l, uint64_t k, uint64_t v) {
  if (lean_is_scalar(l)) return l;
  lean_object* tail = lean_ctor_get(l, 0);
  if (key(l) == k) {
    if (lean_is_exclusive(l)) { lean_ctor_set_uint64(l, sizeof(void*) + 8, v); return l; }
    lean_inc(tail); lean_dec_ref(l);
    return mk(tail, k, v);
  }
  if (lean_is_exclusive(l)) {
    lean_ctor_set(l, 0, NIL);
    lean_ctor_set(l, 0, replace(tail, k, v));
    return l;
  }
  uint64_t k0 = key(l), v0 = val(l);
  lean_inc(tail); lean_dec_ref(l);
  return mk(replace(tail, k, v), k0, v0);
}
static lean_object* erase(lean_object* l, uint64_t k) {
  if (lean_is_scalar(l)) return l;
  lean_object* tail = lean_ctor_get(l, 0);
  if (key(l) == k) {
    if (lean_is_exclusive(l)) { lean_free_small_object(l); return tail; }
    lean_inc(tail); lean_dec_ref(l);
    return tail;
  }
  if (lean_is_exclusive(l)) {
    lean_ctor_set(l, 0, NIL);
    lean_ctor_set(l, 0, erase(tail, k));
    return l;
  }
  uint64_t k0 = key(l), v0 = val(l);
  lean_inc(tail); lean_dec_ref(l);
  return mk(erase(tail, k), k0, v0);
}

static lean_object* expand(lean_object* old) {
  size_t on = lean_array_size(old);
  lean_object* nw = lean_alloc_array(on * 2, on * 2);
  for (size_t i = 0; i < on * 2; i++) lean_array_cptr(nw)[i] = NIL;
  for (size_t i = 0; i < on; i++) {
    lean_object* l = lean_array_get_core(old, i); lean_inc(l);
    for (lean_object* p = l; !lean_is_scalar(p); p = lean_ctor_get(p, 0)) {
      size_t j = mk_idx(on * 2, key(p));
      lean_object* cur = lean_array_get_core(nw, j);
      lean_array_cptr(nw)[j] = mk(cur, key(p), val(p));
    }
    lean_dec(l);
  }
  lean_dec_ref(old);
  return nw;
}

static Map insert(Map m, uint64_t k, uint64_t v) {
  size_t i = mk_idx(lean_array_size(m.buckets), k);
  lean_object* bkt = lean_array_uget(m.buckets, i);
  if (contains(bkt, k)) {
    m.buckets = lean_array_uset(m.buckets, i, NIL);
    m.buckets = lean_array_uset(m.buckets, i, replace(bkt, k, v));
    return m;
  }
  m.buckets = lean_array_uset(m.buckets, i, NIL);
  m.buckets = lean_array_uset(m.buckets, i, mk(bkt, k, v));
  m.size++;
  if (m.size * 4 / 3 > lean_array_size(m.buckets)) m.buckets = expand(m.buckets);
  return m;
}
static Map erase_key(Map m, uint64_t k) {
  size_t i = mk_idx(lean_array_size(m.buckets), k);
  lean_object* bkt = lean_array_uget(m.buckets, i);
  if (contains(bkt, k)) {
    m.buckets = lean_array_uset(m.buckets, i, NIL);
    m.buckets = lean_array_uset(m.buckets, i, erase(bkt, k));
    m.size--;
  } else lean_dec(bkt);
  return m;
}

int main(int argc, char** argv) {
  uint64_t n = arg_n(argc, argv, 10000000);
  uint64_t t0 = now_ns();
  Map m = {0, lean_alloc_array(8, 8)};
  for (size_t i = 0; i < 8; i++) lean_array_cptr(m.buckets)[i] = NIL;
  uint64_t s = n + 1;
  for (uint64_t i = 0; i < n; i++) {
    s = LCG(s);
    uint64_t k = (s >> 40) & 0xFFFFF;
    m = insert(m, k, get_d(lean_array_get_core(m.buckets, mk_idx(lean_array_size(m.buckets), k)), k, 0) + i);
    if (i % 4 == 3) m = erase_key(m, k);
  }
  uint64_t sum = 0;
  for (size_t i = 0, nb = lean_array_size(m.buckets); i < nb; i++)
    for (lean_object* p = lean_array_get_core(m.buckets, i); !lean_is_scalar(p); p = lean_ctor_get(p, 0))
      sum = sum + key(p) * 31 + val(p);
  uint64_t t1 = now_ns();
  printf("%llu %llu\n", (unsigned long long)(sum * 1000003 + m.size), (unsigned long long)(t1 - t0));
  return 0;
}
