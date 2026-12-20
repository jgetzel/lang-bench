#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>

typedef struct { char *d; size_t n, cap; } str;

static void s_reserve(str *s, size_t extra) {
  if (s->n + extra + 1 > s->cap) {
    size_t cap = s->cap ? s->cap : 16;
    while (cap < s->n + extra + 1) cap *= 2;
    s->d = realloc(s->d, cap);
    s->cap = cap;
  }
}
static void s_push(str *s, char c) { s_reserve(s, 1); s->d[s->n++] = c; s->d[s->n] = 0; }
static void s_cat(str *s, const char *p, size_t n) { s_reserve(s, n); memcpy(s->d + s->n, p, n); s->n += n; s->d[s->n] = 0; }
static void s_lit(str *s, const char *p) { s_cat(s, p, strlen(p)); }
static void s_i64(str *s, int64_t v) { char t[32]; int n = snprintf(t, sizeof t, "%lld", (long long)v); s_cat(s, t, (size_t)n); }
static void s_free(str *s) { free(s->d); *s = (str){0, 0, 0}; }
static str s_copy(const str *a) { str r = {0, 0, 0}; s_reserve(&r, a->n); s_cat(&r, a->d ? a->d : "", a->n); return r; }
static int s_eq(const str *a, const str *b) { return a->n == b->n && (a->n == 0 || memcmp(a->d, b->d, a->n) == 0); }
static int s_cmp(const str *a, const str *b) {
  size_t m = a->n < b->n ? a->n : b->n;
  int c = m ? memcmp(a->d, b->d, m) : 0;
  if (c) return c;
  return a->n < b->n ? -1 : a->n > b->n;
}

typedef enum { J_NULL, J_BOOL, J_NUM, J_STR, J_ARR, J_OBJ } jtag;
typedef struct kv kv;
typedef struct json json;
struct json {
  jtag tag;
  int64_t num;
  str s;
  json *items;
  kv *fields;
  size_t n, cap;
};
struct kv { str k; json v; };

static json j_null(void) { return (json){J_NULL, 0, {0, 0, 0}, 0, 0, 0, 0}; }
static json j_bool(int b) { json j = j_null(); j.tag = J_BOOL; j.num = b; return j; }
static json j_num(int64_t n) { json j = j_null(); j.tag = J_NUM; j.num = n; return j; }
static json j_str(str s) { json j = j_null(); j.tag = J_STR; j.s = s; return j; }
static json j_arr(void) { json j = j_null(); j.tag = J_ARR; return j; }
static json j_obj(void) { json j = j_null(); j.tag = J_OBJ; return j; }

static void arr_push(json *a, json v) {
  if (a->n == a->cap) { a->cap = a->cap ? a->cap * 2 : 4; a->items = realloc(a->items, a->cap * sizeof(json)); }
  a->items[a->n++] = v;
}
static void obj_push(json *o, str k, json v) {
  if (o->n == o->cap) { o->cap = o->cap ? o->cap * 2 : 4; o->fields = realloc(o->fields, o->cap * sizeof(kv)); }
  o->fields[o->n++] = (kv){k, v};
}

static void j_free(json *j) {
  switch (j->tag) {
    case J_STR: s_free(&j->s); break;
    case J_ARR: for (size_t i = 0; i < j->n; i++) j_free(&j->items[i]); free(j->items); break;
    case J_OBJ: for (size_t i = 0; i < j->n; i++) { s_free(&j->fields[i].k); j_free(&j->fields[i].v); } free(j->fields); break;
    default: break;
  }
}

static json j_clone(const json *j) {
  json r = *j;
  switch (j->tag) {
    case J_STR: r.s = s_copy(&j->s); break;
    case J_ARR: r.items = malloc((j->n ? j->n : 1) * sizeof(json)); r.cap = j->n; for (size_t i = 0; i < j->n; i++) r.items[i] = j_clone(&j->items[i]); break;
    case J_OBJ: r.fields = malloc((j->n ? j->n : 1) * sizeof(kv)); r.cap = j->n; for (size_t i = 0; i < j->n; i++) r.fields[i] = (kv){s_copy(&j->fields[i].k), j_clone(&j->fields[i].v)}; break;
    default: break;
  }
  return r;
}

static int j_eq(const json *a, const json *b) {
  if (a->tag != b->tag) return 0;
  switch (a->tag) {
    case J_NULL: return 1;
    case J_BOOL: case J_NUM: return a->num == b->num;
    case J_STR: return s_eq(&a->s, &b->s);
    case J_ARR:
      if (a->n != b->n) return 0;
      for (size_t i = 0; i < a->n; i++) if (!j_eq(&a->items[i], &b->items[i])) return 0;
      return 1;
    case J_OBJ:
      if (a->n != b->n) return 0;
      for (size_t i = 0; i < a->n; i++) if (!s_eq(&a->fields[i].k, &b->fields[i].k) || !j_eq(&a->fields[i].v, &b->fields[i].v)) return 0;
      return 1;
  }
  return 0;
}

static void escape(str *out, const str *s) {
  for (size_t i = 0; i < s->n; i++) {
    unsigned char c = (unsigned char)s->d[i];
    switch (c) {
      case '"': s_lit(out, "\\\""); break;
      case '\\': s_lit(out, "\\\\"); break;
      case '\n': s_lit(out, "\\n"); break;
      case '\t': s_lit(out, "\\t"); break;
      case '\r': s_lit(out, "\\r"); break;
      default:
        if (c < 32) { char t[8]; snprintf(t, sizeof t, "\\u00%x%x", c / 16, c % 16); s_lit(out, t); }
        else s_push(out, (char)c);
    }
  }
}

static void compress(str *out, const json *j) {
  switch (j->tag) {
    case J_NULL: s_lit(out, "null"); break;
    case J_BOOL: s_lit(out, j->num ? "true" : "false"); break;
    case J_NUM: s_i64(out, j->num); break;
    case J_STR: s_push(out, '"'); escape(out, &j->s); s_push(out, '"'); break;
    case J_ARR:
      s_push(out, '[');
      for (size_t i = 0; i < j->n; i++) { if (i) s_push(out, ','); compress(out, &j->items[i]); }
      s_push(out, ']');
      break;
    case J_OBJ:
      s_push(out, '{');
      for (size_t i = 0; i < j->n; i++) {
        if (i) s_push(out, ',');
        s_push(out, '"'); escape(out, &j->fields[i].k); s_lit(out, "\":");
        compress(out, &j->fields[i].v);
      }
      s_push(out, '}');
      break;
  }
}

static void indent(str *out, size_t n) { for (size_t i = 0; i < 2 * n; i++) s_push(out, ' '); }

static void pretty(str *out, const json *j, size_t depth) {
  if (j->tag == J_ARR && j->n > 0) {
    s_lit(out, "[\n");
    for (size_t i = 0; i < j->n; i++) {
      if (i) s_lit(out, ",\n");
      indent(out, depth + 1);
      pretty(out, &j->items[i], depth + 1);
    }
    s_push(out, '\n'); indent(out, depth); s_push(out, ']');
  } else if (j->tag == J_ARR) s_lit(out, "[]");
  else if (j->tag == J_OBJ && j->n > 0) {
    s_lit(out, "{\n");
    for (size_t i = 0; i < j->n; i++) {
      if (i) s_lit(out, ",\n");
      indent(out, depth + 1);
      s_push(out, '"'); escape(out, &j->fields[i].k); s_lit(out, "\": ");
      pretty(out, &j->fields[i].v, depth + 1);
    }
    s_push(out, '\n'); indent(out, depth); s_push(out, '}');
  } else if (j->tag == J_OBJ) s_lit(out, "{}");
  else compress(out, j);
}

typedef struct { const char *input; size_t len, pos; str err; } parser;

static int peek(const parser *p) { return p->pos < p->len ? (unsigned char)p->input[p->pos] : -1; }
static void advance(parser *p) { if (p->pos < p->len) p->pos++; }

static int fail(parser *p, const char *msg) {
  s_lit(&p->err, msg);
  char t[48];
  snprintf(t, sizeof t, " at offset %zu", p->pos);
  s_lit(&p->err, t);
  return 0;
}

static void skip_ws(parser *p) {
  int c;
  while ((c = peek(p)) == ' ' || c == '\n' || c == '\t' || c == '\r') advance(p);
}

static int expect(parser *p, char c) {
  int d = peek(p);
  if (d == (unsigned char)c) { advance(p); return 1; }
  char t[96];
  if (d >= 0) snprintf(t, sizeof t, "expected '%c', found '%c'", c, d);
  else snprintf(t, sizeof t, "expected '%c', found end of input", c);
  return fail(p, t);
}

static int keyword(parser *p, const char *kw, json v, json *out) {
  for (; *kw; kw++) if (!expect(p, *kw)) return 0;
  *out = v;
  return 1;
}

static int digit16(int c) {
  if (c >= '0' && c <= '9') return c - '0';
  if (c >= 'a' && c <= 'f') return c - 'a' + 10;
  if (c >= 'A' && c <= 'F') return c - 'A' + 10;
  return -1;
}

static int hex4(parser *p, uint32_t *out) {
  uint32_t v = 0;
  for (int i = 0; i < 4; i++) {
    int c = peek(p);
    if (c < 0) return fail(p, "unterminated escape");
    int d = digit16(c);
    if (d < 0) return fail(p, "bad hex digit");
    v = v * 16 + (uint32_t)d;
    advance(p);
  }
  *out = v;
  return 1;
}

static void push_codepoint(str *s, uint32_t v) {
  if (v >= 0xD800 && v <= 0xDFFF) v = 0;
  if (v < 0x80) s_push(s, (char)v);
  else if (v < 0x800) { s_push(s, (char)(0xC0 | v >> 6)); s_push(s, (char)(0x80 | (v & 0x3F))); }
  else { s_push(s, (char)(0xE0 | v >> 12)); s_push(s, (char)(0x80 | (v >> 6 & 0x3F))); s_push(s, (char)(0x80 | (v & 0x3F))); }
}

static int string(parser *p, str *out) {
  if (!expect(p, '"')) return 0;
  str acc = {0, 0, 0};
  for (;;) {
    int c = peek(p);
    if (c < 0) { s_free(&acc); return fail(p, "unterminated string"); }
    if (c == '"') { advance(p); *out = acc; return 1; }
    if (c == '\\') {
      advance(p);
      int e = peek(p);
      switch (e) {
        case 'n': advance(p); s_push(&acc, '\n'); break;
        case 't': advance(p); s_push(&acc, '\t'); break;
        case 'r': advance(p); s_push(&acc, '\r'); break;
        case '"': advance(p); s_push(&acc, '"'); break;
        case '\\': advance(p); s_push(&acc, '\\'); break;
        case '/': advance(p); s_push(&acc, '/'); break;
        case 'u': {
          advance(p);
          uint32_t v;
          if (!hex4(p, &v)) { s_free(&acc); return 0; }
          push_codepoint(&acc, v);
          break;
        }
        default: s_free(&acc); return fail(p, "bad escape");
      }
    } else { advance(p); s_push(&acc, (char)c); }
  }
}

static int value(parser *p, json *out);

static int number(parser *p, json *out) {
  int neg = peek(p) == '-';
  if (neg) advance(p);
  uint64_t v = 0;
  int n = 0, c;
  while ((c = peek(p)) >= '0' && c <= '9') { advance(p); v = v * 10 + (uint64_t)(c - '0'); n++; }
  if (n == 0) return fail(p, "expected digits");
  *out = j_num(neg ? (int64_t)(0 - v) : (int64_t)v);
  return 1;
}

static int array(parser *p, json *out) {
  json acc = j_arr();
  for (;;) {
    skip_ws(p);
    if (peek(p) == ']') { advance(p); *out = acc; return 1; }
    json v;
    if (!value(p, &v)) { j_free(&acc); return 0; }
    skip_ws(p);
    int c = peek(p);
    if (c == ',') { advance(p); arr_push(&acc, v); }
    else if (c == ']') { advance(p); arr_push(&acc, v); *out = acc; return 1; }
    else { j_free(&v); j_free(&acc); return fail(p, "expected ',' or ']'"); }
  }
}

static int object(parser *p, json *out) {
  json acc = j_obj();
  for (;;) {
    skip_ws(p);
    if (peek(p) == '}') { advance(p); *out = acc; return 1; }
    str k;
    if (!string(p, &k)) { j_free(&acc); return 0; }
    skip_ws(p);
    json v;
    if (!expect(p, ':') || !value(p, &v)) { s_free(&k); j_free(&acc); return 0; }
    skip_ws(p);
    int c = peek(p);
    if (c == ',') { advance(p); obj_push(&acc, k, v); }
    else if (c == '}') { advance(p); obj_push(&acc, k, v); *out = acc; return 1; }
    else { s_free(&k); j_free(&v); j_free(&acc); return fail(p, "expected ',' or '}'"); }
  }
}

static int value(parser *p, json *out) {
  skip_ws(p);
  int c = peek(p);
  switch (c) {
    case -1: return fail(p, "unexpected end of input");
    case 'n': return keyword(p, "null", j_null(), out);
    case 't': return keyword(p, "true", j_bool(1), out);
    case 'f': return keyword(p, "false", j_bool(0), out);
    case '"': { str s; if (!string(p, &s)) return 0; *out = j_str(s); return 1; }
    case '[': advance(p); return array(p, out);
    case '{': advance(p); return object(p, out);
    default:
      if (c == '-' || (c >= '0' && c <= '9')) return number(p, out);
      { char t[32]; snprintf(t, sizeof t, "unexpected '%c'", c); return fail(p, t); }
  }
}

static int parse(const char *s, size_t len, json *out, str *err) {
  parser p = {s, len, 0, {0, 0, 0}};
  json v;
  if (!value(&p, &v)) { *err = p.err; return 0; }
  skip_ws(&p);
  if (peek(&p) >= 0) { j_free(&v); fail(&p, "trailing input"); *err = p.err; return 0; }
  *out = v;
  return 1;
}

static size_t depth(const json *j) {
  size_t m = 0;
  if (j->tag == J_ARR) { for (size_t i = 0; i < j->n; i++) { size_t d = depth(&j->items[i]); if (d > m) m = d; } return 1 + m; }
  if (j->tag == J_OBJ) { for (size_t i = 0; i < j->n; i++) { size_t d = depth(&j->fields[i].v); if (d > m) m = d; } return 1 + m; }
  return 0;
}

static size_t count(const json *j) {
  size_t s = 1;
  if (j->tag == J_ARR) for (size_t i = 0; i < j->n; i++) s += count(&j->items[i]);
  if (j->tag == J_OBJ) for (size_t i = 0; i < j->n; i++) s += count(&j->fields[i].v);
  return s;
}

static int64_t sum_nums(const json *j) {
  int64_t s = 0;
  if (j->tag == J_NUM) return j->num;
  if (j->tag == J_ARR) for (size_t i = 0; i < j->n; i++) s = (int64_t)((uint64_t)s + (uint64_t)sum_nums(&j->items[i]));
  if (j->tag == J_OBJ) for (size_t i = 0; i < j->n; i++) s = (int64_t)((uint64_t)s + (uint64_t)sum_nums(&j->fields[i].v));
  return s;
}

static json sort_keys(const json *j) {
  json r = *j;
  if (j->tag == J_ARR) {
    r.items = malloc((j->n ? j->n : 1) * sizeof(json)); r.cap = j->n;
    for (size_t i = 0; i < j->n; i++) r.items[i] = sort_keys(&j->items[i]);
  } else if (j->tag == J_OBJ) {
    r.fields = malloc((j->n ? j->n : 1) * sizeof(kv)); r.cap = j->n;
    for (size_t i = 0; i < j->n; i++) r.fields[i] = (kv){s_copy(&j->fields[i].k), sort_keys(&j->fields[i].v)};
    for (size_t i = 1; i < r.n; i++) {
      kv x = r.fields[i];
      size_t k = i;
      while (k > 0 && s_cmp(&r.fields[k - 1].k, &x.k) > 0) { r.fields[k] = r.fields[k - 1]; k--; }
      r.fields[k] = x;
    }
  } else return j_clone(j);
  return r;
}

static uint64_t rng_state;
static uint64_t rng_next(void) {
  rng_state = rng_state * 6364136223846793005ull + 1442695040888963407ull;
  return rng_state >> 33;
}

static const char *NAMES[10] = {"id", "name", "tags", "pos", "meta", "items", "value", "kind", "note", "ok"};

static json gen_json(unsigned fuel) {
  uint64_t k = rng_next();
  switch (fuel == 0 ? k % 4 : k % 7) {
    case 0: return j_null();
    case 1: return j_bool(k / 7 % 2 == 0);
    case 2: return j_num((int64_t)(rng_next() % 200000) - 100000);
    case 3: {
      str s = {0, 0, 0};
      s_push(&s, 's');
      s_i64(&s, (int64_t)(rng_next() % 1000));
      s_lit(&s, "\t\"q\"\n");
      return j_str(s);
    }
    case 4: case 5: {
      uint64_t len = rng_next() % 5;
      json a = j_arr();
      for (uint64_t i = 0; i < len; i++) arr_push(&a, gen_json(fuel - 1));
      return a;
    }
    default: {
      uint64_t n = rng_next();
      uint64_t len = n % 5;
      json o = j_obj();
      for (uint64_t i = 0; i < len; i++) {
        str key = {0, 0, 0};
        s_lit(&key, NAMES[(i * 3 + n) % 10]);
        s_i64(&key, (int64_t)i);
        obj_push(&o, key, gen_json(fuel - 1));
      }
      return o;
    }
  }
}

static uint64_t fnv(const str *s, uint64_t h) {
  for (size_t i = 0; i < s->n; i++) h = (h ^ (unsigned char)s->d[i]) * 1099511628211ull;
  return h;
}

int main(int argc, char **argv) {
  size_t n = argc > 1 ? (size_t)atol(argv[1]) : 2000;
  rng_state = 42;
  uint64_t h = 14695981039346656037ull;
  size_t total = 0, bad = 0;
  str sample = {0, 0, 0};
  for (size_t i = 0; i < n; i++) {
    json doc = gen_json(5);
    str flat = {0, 0, 0}, pp = {0, 0, 0};
    compress(&flat, &doc);
    pretty(&pp, &doc, 0);
    json a, b;
    str e1 = {0, 0, 0}, e2 = {0, 0, 0};
    int ok1 = parse(flat.d ? flat.d : "", flat.n, &a, &e1);
    int ok2 = parse(pp.d ? pp.d : "", pp.n, &b, &e2);
    if (ok1 && ok2) {
      if (!j_eq(&a, &doc) || !j_eq(&b, &doc)) bad++;
      json sa = sort_keys(&a), sb = sort_keys(&b);
      str ca = {0, 0, 0}, cb = {0, 0, 0};
      compress(&ca, &sa);
      compress(&cb, &sb);
      if (!s_eq(&ca, &cb)) bad++;
      s_free(&ca); s_free(&cb); j_free(&sa); j_free(&sb);
      total += count(&a) + depth(&a);
      h = fnv(&flat, h);
      h = fnv(&pp, h);
      int64_t sn = sum_nums(&a);
      h ^= (uint64_t)(sn > 0 ? sn : 0);
    } else bad++;
    if (ok1) j_free(&a);
    if (ok2) j_free(&b);
    s_free(&e1); s_free(&e2);
    if (i == 3) { s_free(&sample); sample = pp; } else s_free(&pp);
    s_free(&flat);
    j_free(&doc);
  }
  json t;
  str err = {0, 0, 0};
  const char *bad_doc = "{\"a\": [1, 2 3], \"b\": 1}";
  if (parse(bad_doc, strlen(bad_doc), &t, &err)) printf("unexpected ok\n");
  else printf("error: %s\n", err.d);
  printf("%s\n", sample.d ? sample.d : "");
  printf("docs=%zu nodes=%zu bad=%zu hash=%llu\n", n, total, bad, (unsigned long long)h);
  return bad == 0 ? 0 : 1;
}
