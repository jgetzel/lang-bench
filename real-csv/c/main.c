#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <stdarg.h>

typedef struct { char *data; size_t len, cap; } sbuf;

static void sb_grow(sbuf *b, size_t extra) {
  if (b->len + extra + 1 > b->cap) {
    size_t cap = b->cap ? b->cap : 64;
    while (cap < b->len + extra + 1) cap *= 2;
    b->data = realloc(b->data, cap);
    b->cap = cap;
  }
}
static void sb_str(sbuf *b, const char *s) {
  size_t n = strlen(s);
  sb_grow(b, n);
  memcpy(b->data + b->len, s, n);
  b->len += n;
  b->data[b->len] = 0;
}
static void sb_u64(sbuf *b, uint64_t x) {
  char t[24];
  snprintf(t, sizeof t, "%llu", (unsigned long long)x);
  sb_str(b, t);
}

static uint64_t rng_state;
static uint64_t rng_next(void) {
  rng_state = rng_state * 6364136223846793005ull + 1442695040888963407ull;
  return rng_state >> 33;
}

typedef struct { char *region, *product; uint64_t qty, cents; } row;
typedef struct { uint64_t count, qty, cents; } agg;

static const char *REGIONS[6] = {"north", "south", "east", "west", "central", "overseas"};
static const char *PRODUCTS[8] = {"widget", "gadget", "gizmo", "doohickey", "thingamajig", "whatsit", "sprocket", "flange"};

static sbuf gen_csv(size_t rows, uint64_t seed) {
  rng_state = seed;
  sbuf out = {0, 0, 0};
  sb_str(&out, "region,product,qty,price\n");
  for (size_t i = 0; i < rows; i++) {
    uint64_t a = rng_next(), b = rng_next(), c = rng_next();
    uint64_t price = c % 100000;
    sb_str(&out, REGIONS[a % 6]);
    sb_str(&out, ",");
    sb_str(&out, PRODUCTS[b % 8]);
    sb_str(&out, ",");
    sb_u64(&out, b % 20 + 1);
    sb_str(&out, ",");
    sb_u64(&out, price / 100);
    sb_str(&out, ".");
    if (price % 100 < 10) sb_str(&out, "0");
    sb_u64(&out, price % 100);
    sb_str(&out, "\n");
  }
  return out;
}

static int to_nat(const char *s, size_t len, uint64_t *out) {
  if (len == 0) return 0;
  uint64_t x = 0;
  for (size_t i = 0; i < len; i++) {
    if (s[i] < '0' || s[i] > '9') return 0;
    uint64_t d = (uint64_t)(s[i] - '0');
    if (x > (UINT64_MAX - d) / 10) return 0;
    x = x * 10 + d;
  }
  *out = x;
  return 1;
}

static int parse_cents(const char *s, size_t len, uint64_t *out) {
  const char *dot = memchr(s, '.', len);
  if (!dot) {
    uint64_t d;
    if (!to_nat(s, len, &d)) return 0;
    *out = d * 100;
    return 1;
  }
  const char *rest = dot + 1;
  size_t dl = (size_t)(dot - s), rl = len - dl - 1;
  if (memchr(rest, '.', rl)) return 0;
  uint64_t d, c2;
  if (!to_nat(s, dl, &d)) return 0;
  if (!to_nat(rest, rl, &c2)) return 0;
  if (rl != 2) return 0;
  *out = d * 100 + c2;
  return 1;
}

static char *dupn(const char *s, size_t n) {
  char *r = malloc(n + 1);
  memcpy(r, s, n);
  r[n] = 0;
  return r;
}

typedef struct { row *data; size_t len, cap; } rows;

static int parse_row(const char *line, size_t len, row *out) {
  const char *f[4];
  size_t fl[4];
  size_t nf = 0, start = 0;
  for (size_t i = 0; i <= len; i++) {
    if (i == len || line[i] == ',') {
      if (nf < 4) { f[nf] = line + start; fl[nf] = i - start; }
      nf++;
      start = i + 1;
    }
  }
  if (nf != 4) {
    fprintf(stderr, "expected 4 fields, got %zu: %.*s\n", nf, (int)len, line);
    return 0;
  }
  uint64_t qty, cents;
  if (!to_nat(f[2], fl[2], &qty) || !parse_cents(f[3], fl[3], &cents)) {
    fprintf(stderr, "bad number in: %.*s\n", (int)len, line);
    return 0;
  }
  *out = (row){dupn(f[0], fl[0]), dupn(f[1], fl[1]), qty, cents};
  return 1;
}

static int parse_csv(const char *txt, size_t len, rows *rs) {
  size_t i = 0;
  while (i < len && txt[i] != '\n') i++;
  i++;
  while (i < len) {
    size_t j = i;
    while (j < len && txt[j] != '\n') j++;
    if (j > i) {
      row r;
      if (!parse_row(txt + i, j - i, &r)) return 0;
      if (rs->len == rs->cap) {
        rs->cap = rs->cap ? rs->cap * 2 : 16;
        rs->data = realloc(rs->data, rs->cap * sizeof(row));
      }
      rs->data[rs->len++] = r;
    }
    i = j + 1;
  }
  return 1;
}

typedef struct { char *key; agg val; uint64_t hash; } slot;
typedef struct { slot *slots; size_t cap, len; } map;

static uint64_t hash_bytes(const char *s) {
  uint64_t h = 1469598103934665603ull;
  for (; *s; s++) h = (h ^ (unsigned char)*s) * 1099511628211ull;
  return h;
}

static void map_init(map *m) { m->cap = 16; m->len = 0; m->slots = calloc(m->cap, sizeof(slot)); }

static agg *map_entry(map *m, char *key) {
  if ((m->len + 1) * 4 > m->cap * 3) {
    slot *old = m->slots;
    size_t oc = m->cap;
    m->cap *= 2;
    m->slots = calloc(m->cap, sizeof(slot));
    for (size_t i = 0; i < oc; i++) {
      if (!old[i].key) continue;
      size_t j = old[i].hash & (m->cap - 1);
      while (m->slots[j].key) j = (j + 1) & (m->cap - 1);
      m->slots[j] = old[i];
    }
    free(old);
  }
  uint64_t h = hash_bytes(key);
  size_t j = h & (m->cap - 1);
  while (m->slots[j].key) {
    if (m->slots[j].hash == h && strcmp(m->slots[j].key, key) == 0) { free(key); return &m->slots[j].val; }
    j = (j + 1) & (m->cap - 1);
  }
  m->slots[j].key = key;
  m->slots[j].hash = h;
  m->len++;
  return &m->slots[j].val;
}

static char *fmt(const char *f, ...) {
  va_list ap, ap2;
  va_start(ap, f);
  va_copy(ap2, ap);
  int n = vsnprintf(0, 0, f, ap);
  va_end(ap);
  char *r = malloc((size_t)n + 1);
  vsnprintf(r, (size_t)n + 1, f, ap2);
  va_end(ap2);
  return r;
}

static void aggregate(const rows *rs, map *m) {
  map_init(m);
  for (size_t i = 0; i < rs->len; i++) {
    const row *r = &rs->data[i];
    agg *a = map_entry(m, fmt("%s/%s", r->region, r->product));
    a->count += 1;
    a->qty += r->qty;
    a->cents += r->qty * r->cents;
  }
}

static int cmp_slot(const void *a, const void *b) { return strcmp((*(const slot *const *)a)->key, (*(const slot *const *)b)->key); }

static slot **sorted_slots(const map *m) {
  slot **v = malloc(m->len * sizeof(slot *));
  size_t k = 0;
  for (size_t i = 0; i < m->cap; i++) if (m->slots[i].key) v[k++] = &m->slots[i];
  qsort(v, m->len, sizeof(slot *), cmp_slot);
  return v;
}

static char *fmt_money(uint64_t c) {
  return fmt("%llu.%s%llu", (unsigned long long)(c / 100), c % 100 < 10 ? "0" : "", (unsigned long long)(c % 100));
}

static uint64_t hash_str(uint64_t h, const char *s) {
  for (; *s; s++) h = (h ^ (unsigned char)*s) * 1099511628211ull;
  return h;
}

int main(int argc, char **argv) {
  size_t n = argc > 1 ? (size_t)atol(argv[1]) : 100000;
  sbuf txt = gen_csv(n, 99);
  rows rs = {0, 0, 0};
  if (!parse_csv(txt.data, txt.len, &rs)) return 1;
  map m;
  aggregate(&rs, &m);
  slot **items = sorted_slots(&m);
  uint64_t h = 1469598103934665603ull;
  for (size_t i = 0; i < m.len; i++) {
    const agg *a = &items[i]->val;
    char *money = fmt_money(a->cents);
    char *line = fmt("%s n=%llu qty=%llu total=%s", items[i]->key, (unsigned long long)a->count, (unsigned long long)a->qty, money);
    h = hash_str(h, line);
    free(money); free(line);
  }
  map by_region;
  map_init(&by_region);
  for (size_t i = 0; i < rs.len; i++) map_entry(&by_region, dupn(rs.data[i].region, strlen(rs.data[i].region)))->cents += rs.data[i].qty * rs.data[i].cents;
  slot **v = sorted_slots(&by_region);
  for (size_t i = 0; i < by_region.len; i++) {
    char *s = fmt("%s:%llu", v[i]->key, (unsigned long long)v[i]->val.cents);
    h = hash_str(h, s);
    free(s);
  }
  printf("%llu %zu %zu\n", (unsigned long long)h, rs.len, m.len);
  return 0;
}
