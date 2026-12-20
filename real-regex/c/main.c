#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>

typedef enum { EMPTY, EPS, CHR, ANY, CLS, SEQ, ALT, STAR } tag;
typedef struct { unsigned char lo, hi; } range;
typedef struct { int neg; range *ranges; size_t n; } cls;
typedef struct re {
  tag t;
  unsigned char c;
  cls *cl;
  struct re *a, *b;
} re;

static re EMPTY_N = {EMPTY, 0, 0, 0, 0}, EPS_N = {EPS, 0, 0, 0, 0}, ANY_N = {ANY, 0, 0, 0, 0};

static re *node(tag t, unsigned char c, cls *cl, re *a, re *b) {
  re *r = malloc(sizeof(re));
  *r = (re){t, c, cl, a, b};
  return r;
}

static int re_eq(const re *a, const re *b) {
  if (a->t != b->t) return 0;
  switch (a->t) {
    case EMPTY: case EPS: case ANY: return 1;
    case CHR: return a->c == b->c;
    case CLS:
      if (a->cl->neg != b->cl->neg || a->cl->n != b->cl->n) return 0;
      for (size_t i = 0; i < a->cl->n; i++)
        if (a->cl->ranges[i].lo != b->cl->ranges[i].lo || a->cl->ranges[i].hi != b->cl->ranges[i].hi) return 0;
      return 1;
    case SEQ: case ALT: return re_eq(a->a, b->a) && re_eq(a->b, b->b);
    case STAR: return re_eq(a->a, b->a);
  }
  return 0;
}

static re *mk_seq(re *a, re *b) {
  if (a->t == EMPTY || b->t == EMPTY) return &EMPTY_N;
  if (a->t == EPS) return b;
  if (b->t == EPS) return a;
  return node(SEQ, 0, 0, a, b);
}

static int rank(const re *r) { return (int)r->t; }

static int re_cmp(const re *a, const re *b) {
  if (a->t == CHR && b->t == CHR) return a->c < b->c ? -1 : a->c > b->c;
  int ra = rank(a), rb = rank(b);
  return ra < rb ? -1 : ra > rb;
}

static re *mk_alt(re *a, re *b) {
  if (a->t == EMPTY) return b;
  if (b->t == EMPTY) return a;
  if (re_eq(a, b)) return a;
  if (a->t == ALT) {
    if (re_eq(a->b, b) || re_eq(a->a, b)) return a;
    return node(ALT, 0, 0, a, b);
  }
  if (re_cmp(a, b) > 0) return node(ALT, 0, 0, b, a);
  return node(ALT, 0, 0, a, b);
}

static re *mk_star(re *r) {
  if (r->t == STAR) return r;
  if (r->t == EPS || r->t == EMPTY) return &EPS_N;
  return node(STAR, 0, 0, r, 0);
}

static int in_class(const cls *k, unsigned char c) {
  int hit = 0;
  for (size_t i = 0; i < k->n; i++) if (k->ranges[i].lo <= c && c <= k->ranges[i].hi) { hit = 1; break; }
  return hit != k->neg;
}

static int nullable(const re *r) {
  switch (r->t) {
    case EMPTY: case CHR: case ANY: case CLS: return 0;
    case EPS: case STAR: return 1;
    case SEQ: return nullable(r->a) && nullable(r->b);
    case ALT: return nullable(r->a) || nullable(r->b);
  }
  return 0;
}

static re *deriv(unsigned char c, re *r) {
  switch (r->t) {
    case EMPTY: case EPS: return &EMPTY_N;
    case CHR: return c == r->c ? &EPS_N : &EMPTY_N;
    case ANY: return &EPS_N;
    case CLS: return in_class(r->cl, c) ? &EPS_N : &EMPTY_N;
    case SEQ: {
      re *d = mk_seq(deriv(c, r->a), r->b);
      return nullable(r->a) ? mk_alt(d, deriv(c, r->b)) : d;
    }
    case ALT: return mk_alt(deriv(c, r->a), deriv(c, r->b));
    case STAR: return mk_seq(deriv(c, r->a), r);
  }
  return &EMPTY_N;
}

static int matches_full(re *r, const unsigned char *s, size_t n) {
  for (size_t i = 0; i < n; i++) r = deriv(s[i], r);
  return nullable(r);
}

static long longest_at(re *r, const unsigned char *s, size_t len, size_t i) {
  size_t n = 0, p = i;
  long best = -1;
  for (;;) {
    if (nullable(r)) best = (long)n;
    if (p >= len || r->t == EMPTY) return best;
    r = deriv(s[p], r);
    p++;
    n++;
  }
}

typedef struct { size_t pos, len; } match;
typedef struct { match *data; size_t len, cap; } matches;

static void find_all(re *r, const unsigned char *s, size_t len, matches *acc) {
  acc->len = 0;
  size_t p = 0;
  while (p < len) {
    long n = longest_at(r, s, len, p);
    if (n > 0) {
      if (acc->len == acc->cap) {
        acc->cap = acc->cap ? acc->cap * 2 : 8;
        acc->data = realloc(acc->data, acc->cap * sizeof(match));
      }
      acc->data[acc->len++] = (match){p, (size_t)n};
      p += (size_t)n;
    } else p++;
  }
}

typedef struct { const char *cs; size_t len, i; char err[96]; } parser;

static int peek(const parser *p) { return p->i < p->len ? (unsigned char)p->cs[p->i] : -1; }
static void bump(parser *p) { p->i++; }
static re *fail(parser *p, const char *m) {
  snprintf(p->err, sizeof p->err, "regex: %s at %zu", m, p->i);
  return 0;
}

static re *alt(parser *p);

static cls *mk_cls(int neg, const range *rs, size_t n) {
  cls *k = malloc(sizeof(cls));
  k->neg = neg;
  k->n = n;
  k->ranges = malloc((n ? n : 1) * sizeof(range));
  memcpy(k->ranges, rs, n * sizeof(range));
  return k;
}

static re *class_(parser *p) {
  int neg = peek(p) == '^';
  if (neg) bump(p);
  range acc[256];
  size_t n = 0;
  for (int it = 0; it < 256; it++) {
    int c = peek(p);
    if (c < 0) return fail(p, "unterminated class");
    if (c == ']') { bump(p); return node(CLS, 0, mk_cls(neg, acc, n), 0, 0); }
    int lo = c;
    bump(p);
    int next = p->i + 1 < p->len ? (unsigned char)p->cs[p->i + 1] : -1;
    if (peek(p) == '-' && next >= 0 && next != ']') {
      acc[n++] = (range){(unsigned char)lo, (unsigned char)next};
      p->i += 2;
    } else acc[n++] = (range){(unsigned char)lo, (unsigned char)lo};
  }
  return fail(p, "class too long");
}

static re *atom(parser *p) {
  int c = peek(p);
  if (c < 0) return fail(p, "unexpected end");
  if (c == '(') {
    bump(p);
    re *r = alt(p);
    if (!r) return 0;
    if (peek(p) != ')') return fail(p, "expected ')'");
    bump(p);
    return r;
  }
  if (c == '[') { bump(p); return class_(p); }
  if (c == '.') { bump(p); return &ANY_N; }
  if (c == '\\') {
    bump(p);
    int d = peek(p);
    if (d < 0) return fail(p, "dangling backslash");
    bump(p);
    if (d == 'd') return node(CLS, 0, mk_cls(0, (range[]){{'0', '9'}}, 1), 0, 0);
    if (d == 'w') return node(CLS, 0, mk_cls(0, (range[]){{'a', 'z'}, {'A', 'Z'}, {'0', '9'}, {'_', '_'}}, 4), 0, 0);
    if (d == 's') return node(CLS, 0, mk_cls(0, (range[]){{' ', ' '}, {'\t', '\t'}, {'\n', '\n'}}, 3), 0, 0);
    return node(CHR, (unsigned char)d, 0, 0, 0);
  }
  if (c == '*' || c == '+' || c == '?') {
    char t[40];
    snprintf(t, sizeof t, "nothing to repeat '%c'", c);
    return fail(p, t);
  }
  bump(p);
  return node(CHR, (unsigned char)c, 0, 0, 0);
}

static re *rep(parser *p) {
  re *a = atom(p);
  if (!a) return 0;
  for (;;) {
    int c = peek(p);
    if (c == '*') { bump(p); a = mk_star(a); }
    else if (c == '+') { bump(p); a = mk_seq(a, mk_star(a)); }
    else if (c == '?') { bump(p); a = mk_alt(&EPS_N, a); }
    else return a;
  }
}

static re *seq(parser *p) {
  int c = peek(p);
  if (c < 0 || c == '|' || c == ')') return &EPS_N;
  re *a = rep(p);
  if (!a) return 0;
  re *b = seq(p);
  if (!b) return 0;
  return mk_seq(a, b);
}

static re *alt(parser *p) {
  re *a = seq(p);
  if (!a) return 0;
  if (peek(p) == '|') {
    bump(p);
    re *b = alt(p);
    if (!b) return 0;
    return mk_alt(a, b);
  }
  return a;
}

static re *parse(const char *src, char *err) {
  parser p = {src, strlen(src), 0, {0}};
  re *r = alt(&p);
  if (r && peek(&p) >= 0) r = fail(&p, "unbalanced ')'");
  if (!r) strcpy(err, p.err);
  return r;
}

static size_t size(const re *r) {
  switch (r->t) {
    case SEQ: case ALT: return 1 + size(r->a) + size(r->b);
    case STAR: return 1 + size(r->a);
    default: return 1;
  }
}

static const char *PATTERNS[12] = {
  "a(b|c)*d", "[a-c]+x?", "(ab|ba)*", "[^ ]+@[a-z]+\\.com", "\\d\\d*-\\d+", "(a|b)*abb", "x.y.z", "(foo|bar|baz)+[0-9]",
  "[a-f0-9]+", "\\w+ \\w+", "((a?)*b)*c", "a*a*a*b",
};

static void gen_text(uint64_t seed, unsigned char *out, size_t n) {
  static const char alphabet[] = "abcdefx yz.@-0123456789";
  uint64_t x = seed;
  for (size_t i = 0; i < n; i++) {
    x = x * 6364136223846793005ull + 1442695040888963407ull;
    out[i] = (unsigned char)alphabet[(x >> 33) % (sizeof alphabet - 1)];
  }
}

int main(int argc, char **argv) {
  uint64_t n = argc > 1 ? (uint64_t)atoll(argv[1]) : 200;
  uint64_t h = 1469598103934665603ull;
  size_t total = 0, full = 0, rejected = 0;
  matches ms = {0, 0, 0};
  char err[96];
  for (int pi = 0; pi < 12; pi++) {
    const char *src = PATTERNS[pi];
    re *r = parse(src, err);
    if (!r) { printf("%s\n", err); return 1; }
    size_t m = 0;
    for (uint64_t k = 0; k < n; k++) {
      unsigned char t[60];
      gen_text(k + 17, t, 60);
      find_all(r, t, 60, &ms);
      m += ms.len;
      for (size_t j = 0; j < ms.len; j++) h = (h ^ (uint64_t)(ms.data[j].pos * 131 + ms.data[j].len)) * 1099511628211ull;
      if (matches_full(r, t, 6)) full++;
    }
    total += m;
    printf("%s: size=%zu matches=%zu\n", src, size(r), m);
  }
  const char *bads[5] = {"(ab", "a)", "*a", "[a-", "\\"};
  for (int i = 0; i < 5; i++) {
    if (parse(bads[i], err)) printf("accepted bad pattern %s\n", bads[i]);
    else { rejected++; printf("%s\n", err); }
  }
  printf("texts=%llu matches=%zu full=%zu rejected=%zu hash=%llu\n", (unsigned long long)n, total, full, rejected, (unsigned long long)h);
  return 0;
}
