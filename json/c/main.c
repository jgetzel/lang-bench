// JSON parse and query: build the text of N coordinate records, parse it with a recursive-descent parser into a tree, then
// sum the coordinates, the name lengths and the node count. Written for this suite after the task of kostya/benchmarks' json
// (which uses each language's JSON library; here the same hand-written parser in every language).
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct { char *buf; size_t len, cap; } Str;
static void str_push(Str *s, const char *p, size_t n) {
  if (s->len + n + 1 > s->cap) { s->cap = (s->len + n + 1) * 2; s->buf = realloc(s->buf, s->cap); }
  memcpy(s->buf + s->len, p, n); s->len += n; s->buf[s->len] = 0;
}

typedef enum { J_NULL, J_BOOL, J_NUM, J_STR, J_ARR, J_OBJ } JType;
typedef struct Json Json;
typedef struct Member Member;
struct Json {
  JType type;
  union {
    bool b;
    long n;
    Str s;
    struct { Json *items; size_t len, cap; } arr;
    struct { Member *items; size_t len, cap; } obj;
  };
};
struct Member { Str key; Json val; };

typedef struct { const char *in; size_t pos, len; } Parser;

static void fail(const Parser *p, const char *msg) { fprintf(stderr, "error: %s at offset %zu\n", msg, p->pos); exit(1); }
static int peek(const Parser *p) { return p->pos < p->len ? (unsigned char)p->in[p->pos] : -1; }
static void skip_ws(Parser *p) { for (int c; (c = peek(p)) == ' ' || c == '\n' || c == '\t' || c == '\r';) p->pos++; }
static void expect(Parser *p, char c) { if (peek(p) != c) fail(p, "unexpected character"); p->pos++; }
static void keyword(Parser *p, const char *kw) { for (; *kw; kw++) expect(p, *kw); }

static unsigned hex4(Parser *p) {
  unsigned v = 0;
  for (int i = 0; i < 4; i++) {
    int c = peek(p), d;
    if (c >= '0' && c <= '9') d = c - '0';
    else if (c >= 'a' && c <= 'f') d = c - 'a' + 10;
    else if (c >= 'A' && c <= 'F') d = c - 'A' + 10;
    else { fail(p, "bad hex digit"); return 0; }
    v = v * 16 + d; p->pos++;
  }
  return v;
}

static Str string(Parser *p) {
  expect(p, '"');
  Str s = {0};
  str_push(&s, "", 0);
  for (;;) {
    int c = peek(p);
    if (c < 0) fail(p, "unterminated string");
    p->pos++;
    if (c == '"') return s;
    char ch = c;
    if (c == '\\') {
      c = peek(p); p->pos++;
      switch (c) {
      case 'n': ch = '\n'; break;
      case 't': ch = '\t'; break;
      case 'r': ch = '\r'; break;
      case '"': case '\\': case '/': ch = c; break;
      case 'u': {
        unsigned v = hex4(p);
        if (v < 0x80) { ch = v; break; }
        char u[3]; size_t n = 0;
        if (v < 0x800) { u[n++] = 0xC0 | v >> 6; } else { u[n++] = 0xE0 | v >> 12; u[n++] = 0x80 | (v >> 6 & 0x3F); }
        u[n++] = 0x80 | (v & 0x3F);
        str_push(&s, u, n);
        continue;
      }
      default: fail(p, "bad escape");
      }
    }
    str_push(&s, &ch, 1);
  }
}

static Json value(Parser *p);

static Json number(Parser *p) {
  bool neg = peek(p) == '-';
  if (neg) p->pos++;
  long v = 0; int n = 0;
  for (int c; (c = peek(p)) >= '0' && c <= '9'; n++) { v = v * 10 + (c - '0'); p->pos++; }
  if (n == 0) fail(p, "expected digits");
  return (Json){.type = J_NUM, .n = neg ? -v : v};
}

static Json array(Parser *p) {
  Json a = {.type = J_ARR};
  for (;;) {
    skip_ws(p);
    if (peek(p) == ']') { p->pos++; return a; }
    Json v = value(p);
    if (a.arr.len == a.arr.cap) { a.arr.cap = a.arr.cap ? a.arr.cap * 2 : 4; a.arr.items = realloc(a.arr.items, a.arr.cap * sizeof(Json)); }
    a.arr.items[a.arr.len++] = v;
    skip_ws(p);
    if (peek(p) == ',') p->pos++;
    else if (peek(p) != ']') fail(p, "expected ',' or ']'");
  }
}

static Json object(Parser *p) {
  Json o = {.type = J_OBJ};
  for (;;) {
    skip_ws(p);
    if (peek(p) == '}') { p->pos++; return o; }
    Str k = string(p);
    skip_ws(p);
    expect(p, ':');
    Json v = value(p);
    if (o.obj.len == o.obj.cap) { o.obj.cap = o.obj.cap ? o.obj.cap * 2 : 4; o.obj.items = realloc(o.obj.items, o.obj.cap * sizeof(Member)); }
    o.obj.items[o.obj.len++] = (Member){k, v};
    skip_ws(p);
    if (peek(p) == ',') p->pos++;
    else if (peek(p) != '}') fail(p, "expected ',' or '}'");
  }
}

static Json value(Parser *p) {
  skip_ws(p);
  int c = peek(p);
  switch (c) {
  case 'n': keyword(p, "null"); return (Json){.type = J_NULL};
  case 't': keyword(p, "true"); return (Json){.type = J_BOOL, .b = true};
  case 'f': keyword(p, "false"); return (Json){.type = J_BOOL, .b = false};
  case '"': return (Json){.type = J_STR, .s = string(p)};
  case '[': p->pos++; return array(p);
  case '{': p->pos++; return object(p);
  default:
    if (c == '-' || (c >= '0' && c <= '9')) return number(p);
    fail(p, c < 0 ? "unexpected end of input" : "unexpected character");
    return (Json){0};
  }
}

static Json parse(const char *text, size_t len) {
  Parser p = {text, 0, len};
  Json v = value(&p);
  skip_ws(&p);
  if (peek(&p) >= 0) fail(&p, "trailing input");
  return v;
}

static const Json *get(const Json *j, const char *key) {
  if (j->type == J_OBJ)
    for (size_t i = 0; i < j->obj.len; i++)
      if (strcmp(j->obj.items[i].key.buf, key) == 0) return &j->obj.items[i].val;
  fprintf(stderr, "error: no key %s\n", key); exit(1);
}

static long count(const Json *j) {
  long n = 1;
  if (j->type == J_ARR) for (size_t i = 0; i < j->arr.len; i++) n += count(&j->arr.items[i]);
  if (j->type == J_OBJ) for (size_t i = 0; i < j->obj.len; i++) n += count(&j->obj.items[i].val);
  return n;
}

static void json_free(Json *j) {
  if (j->type == J_STR) free(j->s.buf);
  if (j->type == J_ARR) { for (size_t i = 0; i < j->arr.len; i++) json_free(&j->arr.items[i]); free(j->arr.items); }
  if (j->type == J_OBJ) { for (size_t i = 0; i < j->obj.len; i++) { free(j->obj.items[i].key.buf); json_free(&j->obj.items[i].val); } free(j->obj.items); }
}

static unsigned long rng = 42;
static long next(void) { rng = rng * 6364136223846793005ul + 1442695040888963407ul; return rng >> 33; }

static Str generate(long n) {
  Str s = {0};
  char rec[160];
  const char *open = "{\"coordinates\":[", *close = "\n], \"info\": \"some info\"}";
  str_push(&s, open, strlen(open));
  for (long i = 0; i < n; i++) {
    long x = next() % 200000 - 100000, y = next() % 200000 - 100000, z = next() % 200000 - 100000, k = next() % 1000;
    int len = snprintf(rec, sizeof rec, "%s\n  {\"x\": %ld, \"y\": %ld, \"z\": %ld, \"name\": \"n%ld\\t\\\"q\\\"\", \"opts\": {\"1\": [1, true, null]}}",
                       i > 0 ? "," : "", x, y, z, k);
    str_push(&s, rec, len);
  }
  str_push(&s, close, strlen(close));
  return s;
}

int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 1000;
  Str text = generate(n);
  Json root = parse(text.buf, text.len);
  const Json *coords = get(&root, "coordinates");
  long sx = 0, sy = 0, sz = 0, names = 0;
  for (size_t i = 0; i < coords->arr.len; i++) {
    const Json *c = &coords->arr.items[i];
    sx += get(c, "x")->n; sy += get(c, "y")->n; sz += get(c, "z")->n;
    names += get(c, "name")->s.len;
  }
  printf("%ld %ld %ld %ld %ld %ld\n", n, sx, sy, sz, names, count(&root));
  json_free(&root);
  free(text.buf);
  return 0;
}
