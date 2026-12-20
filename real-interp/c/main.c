#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <stdarg.h>

static char err[256];
static int failf(const char *f, ...) {
  va_list ap;
  va_start(ap, f);
  vsnprintf(err, sizeof err, f, ap);
  va_end(ap);
  return 0;
}

#define VEC(T) struct { T *v; size_t n, cap; }
#define VPUSH(vec, x) do { \
    if ((vec).n == (vec).cap) { (vec).cap = (vec).cap ? (vec).cap * 2 : 4; (vec).v = realloc((vec).v, (vec).cap * sizeof(*(vec).v)); } \
    (vec).v[(vec).n++] = (x); } while (0)

static char *dupn(const char *s, size_t n) {
  char *r = malloc(n + 1);
  memcpy(r, s, n);
  r[n] = 0;
  return r;
}
static int is_digit(int c) { return c >= '0' && c <= '9'; }
static int is_alpha(int c) { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z'); }

typedef enum { T_NUM, T_ID, T_KW, T_SYM, T_EOF } tkind;
typedef struct { tkind k; int64_t n; const char *s; } tok;
typedef VEC(tok) toks;
static const tok EOF_TOK = {T_EOF, 0, ""};

static const char *repr(tok t) {
  static char b[128];
  switch (t.k) {
    case T_NUM: snprintf(b, sizeof b, "Tok.num %lld", (long long)t.n); break;
    case T_ID: snprintf(b, sizeof b, "Tok.id \"%s\"", t.s); break;
    case T_KW: snprintf(b, sizeof b, "Tok.kw \"%s\"", t.s); break;
    case T_SYM: snprintf(b, sizeof b, "Tok.sym \"%s\"", t.s); break;
    case T_EOF: snprintf(b, sizeof b, "Tok.eof"); break;
  }
  return b;
}

static const char *KEYWORDS[7] = {"let", "if", "else", "while", "fn", "return", "print"};
static const char *TWO[6] = {"==", "!=", "<=", ">=", "&&", "||"};

static int lex(const char *s, toks *acc) {
  size_t len = strlen(s), i = 0;
  while (i < len) {
    int c = (unsigned char)s[i];
    if (c == ' ' || c == '\n' || c == '\t') i++;
    else if (c == '#') { while (i < len && s[i] != '\n') i++; }
    else if (is_digit(c)) {
      uint64_t n = 0;
      size_t j = i;
      while (j < len && is_digit(s[j])) { n = n * 10 + (uint64_t)(s[j] - '0'); j++; }
      VPUSH(*acc, ((tok){T_NUM, (int64_t)n, 0}));
      i = j;
    } else if (is_alpha(c) || c == '_') {
      size_t j = i;
      while (j < len && (is_alpha(s[j]) || is_digit(s[j]) || s[j] == '_')) j++;
      char *w = dupn(s + i, j - i);
      int kw = 0;
      for (int k = 0; k < 7; k++) if (strcmp(w, KEYWORDS[k]) == 0) kw = 1;
      VPUSH(*acc, ((tok){kw ? T_KW : T_ID, 0, w}));
      i = j;
    } else {
      int two = 0;
      if (i + 1 < len)
        for (int k = 0; k < 6; k++) if (TWO[k][0] == c && TWO[k][1] == s[i + 1]) two = 1;
      if (two) { VPUSH(*acc, ((tok){T_SYM, 0, dupn(s + i, 2)})); i += 2; }
      else if (strchr("+-*/%<>=(){}[];,!", c)) { VPUSH(*acc, ((tok){T_SYM, 0, dupn(s + i, 1)})); i += 1; }
      else return failf("lex: unexpected '%c' at %zu", c, i);
    }
  }
  VPUSH(*acc, EOF_TOK);
  return 1;
}

typedef enum { O_NONE, O_OR, O_AND, O_EQ, O_NE, O_LT, O_GT, O_LE, O_GE, O_ADD, O_SUB, O_MUL, O_DIV, O_MOD } opk;

static opk op_of(const char *s) {
  static const char *names[] = {"", "||", "&&", "==", "!=", "<", ">", "<=", ">=", "+", "-", "*", "/", "%"};
  for (int k = 1; k < 14; k++) if (strcmp(s, names[k]) == 0) return (opk)k;
  return O_NONE;
}

static unsigned prec(opk op) {
  switch (op) {
    case O_OR: return 1;
    case O_AND: return 2;
    case O_EQ: case O_NE: return 3;
    case O_LT: case O_GT: case O_LE: case O_GE: return 4;
    case O_ADD: case O_SUB: return 5;
    case O_MUL: case O_DIV: case O_MOD: return 6;
    default: return 0;
  }
}

typedef enum { E_LIT, E_VAR, E_BIN, E_NEG, E_NOT, E_CALL, E_IDX, E_ARR } ekind;
typedef struct expr expr;
typedef VEC(expr *) elist;
struct expr {
  ekind k;
  int64_t n;
  const char *name;
  opk op;
  expr *a, *b;
  elist args;
};

typedef enum { S_LET, S_SET, S_SETIDX, S_IF, S_WHILE, S_RET, S_PRINT, S_EXPR } skind;
typedef struct stmt stmt;
typedef VEC(stmt) block;
struct stmt {
  skind k;
  const char *name;
  expr *e, *idx;
  block t, f;
};

typedef struct { const char *name; VEC(const char *) params; block body; } fndef;

typedef struct { toks ts; size_t i; } parser;

static expr *mk(expr e) { expr *p = malloc(sizeof(expr)); *p = e; return p; }

static tok peek(const parser *p) { return p->i < p->ts.n ? p->ts.v[p->i] : EOF_TOK; }
static int is_sym(const parser *p, const char *s) { tok t = peek(p); return t.k == T_SYM && strcmp(t.s, s) == 0; }
static int is_kw(const parser *p, const char *s) { tok t = peek(p); return t.k == T_KW && strcmp(t.s, s) == 0; }
static tok next(parser *p) { tok t = peek(p); p->i++; return t; }
static int expect_sym(parser *p, const char *c) {
  tok t = next(p);
  if (!(t.k == T_SYM && strcmp(t.s, c) == 0)) return failf("parse: expected '%s', got %s", c, repr(t));
  return 1;
}
static const char *expect_id(parser *p) {
  tok t = next(p);
  if (t.k == T_ID) return t.s;
  failf("parse: expected identifier, got %s", repr(t));
  return 0;
}

static expr *expr_(parser *p, unsigned min_prec);
static int list(parser *p, const char *close, elist *acc);
static int block_(parser *p, block *out);
static int stmt_(parser *p, stmt *out);

static expr *postfix_idx(parser *p, expr *e) {
  while (is_sym(p, "[")) {
    next(p);
    expr *i = expr_(p, 1);
    if (!i || !expect_sym(p, "]")) return 0;
    e = mk((expr){E_IDX, 0, 0, O_NONE, e, i, {0, 0, 0}});
  }
  return e;
}

static expr *atom(parser *p) {
  tok t = next(p);
  if (t.k == T_NUM) return mk((expr){E_LIT, t.n, 0, O_NONE, 0, 0, {0, 0, 0}});
  if (t.k == T_SYM && strcmp(t.s, "(") == 0) {
    expr *e = expr_(p, 1);
    if (!e || !expect_sym(p, ")")) return 0;
    return e;
  }
  if (t.k == T_SYM && (strcmp(t.s, "-") == 0 || strcmp(t.s, "!") == 0)) {
    expr *a = atom(p);
    if (!a) return 0;
    return mk((expr){t.s[0] == '-' ? E_NEG : E_NOT, 0, 0, O_NONE, a, 0, {0, 0, 0}});
  }
  if (t.k == T_SYM && strcmp(t.s, "[") == 0) {
    elist xs = {0, 0, 0};
    if (!list(p, "]", &xs)) return 0;
    return mk((expr){E_ARR, 0, 0, O_NONE, 0, 0, xs});
  }
  if (t.k == T_ID) {
    if (is_sym(p, "(")) {
      next(p);
      elist xs = {0, 0, 0};
      if (!list(p, ")", &xs)) return 0;
      return mk((expr){E_CALL, 0, t.s, O_NONE, 0, 0, xs});
    }
    return postfix_idx(p, mk((expr){E_VAR, 0, t.s, O_NONE, 0, 0, {0, 0, 0}}));
  }
  failf("parse: unexpected %s", repr(t));
  return 0;
}

static int list(parser *p, const char *close, elist *acc) {
  if (is_sym(p, close)) { next(p); return 1; }
  for (;;) {
    expr *e = expr_(p, 1);
    if (!e) return 0;
    VPUSH(*acc, e);
    tok t = next(p);
    if (t.k == T_SYM && strcmp(t.s, ",") == 0) continue;
    if (t.k == T_SYM) return strcmp(t.s, close) == 0 ? 1 : failf("parse: expected '%s'", close);
    return failf("parse: bad list");
  }
}

static expr *expr_(parser *p, unsigned min_prec) {
  expr *lhs = atom(p);
  if (!lhs) return 0;
  for (;;) {
    tok t = peek(p);
    if (t.k != T_SYM) break;
    opk op = op_of(t.s);
    unsigned pr = prec(op);
    if (pr == 0 || pr < min_prec) break;
    next(p);
    expr *rhs = expr_(p, pr + 1);
    if (!rhs) return 0;
    lhs = mk((expr){E_BIN, 0, 0, op, lhs, rhs, {0, 0, 0}});
  }
  return lhs;
}

static int block_(parser *p, block *out) {
  if (!expect_sym(p, "{")) return 0;
  while (!is_sym(p, "}")) {
    stmt s;
    if (!stmt_(p, &s)) return 0;
    VPUSH(*out, s);
  }
  next(p);
  return 1;
}

static stmt mks(skind k, const char *name, expr *e, expr *idx) { return (stmt){k, name, e, idx, {0, 0, 0}, {0, 0, 0}}; }

static int expr_stmt(parser *p, stmt *out) {
  expr *e = expr_(p, 1);
  if (!e || !expect_sym(p, ";")) return 0;
  *out = mks(S_EXPR, 0, e, 0);
  return 1;
}

static int simple(parser *p, skind k, const char *name, stmt *out) {
  expr *e = expr_(p, 1);
  if (!e || !expect_sym(p, ";")) return 0;
  *out = mks(k, name, e, 0);
  return 1;
}

static int stmt_(parser *p, stmt *out) {
  tok t = peek(p);
  if (t.k == T_KW && strcmp(t.s, "let") == 0) {
    next(p);
    const char *x = expect_id(p);
    if (!x || !expect_sym(p, "=")) return 0;
    return simple(p, S_LET, x, out);
  }
  if (t.k == T_KW && strcmp(t.s, "print") == 0) { next(p); return simple(p, S_PRINT, 0, out); }
  if (t.k == T_KW && strcmp(t.s, "return") == 0) { next(p); return simple(p, S_RET, 0, out); }
  if (t.k == T_KW && strcmp(t.s, "while") == 0) {
    next(p);
    expr *c = expr_(p, 1);
    if (!c) return 0;
    *out = mks(S_WHILE, 0, c, 0);
    return block_(p, &out->t);
  }
  if (t.k == T_KW && strcmp(t.s, "if") == 0) {
    next(p);
    expr *c = expr_(p, 1);
    if (!c) return 0;
    *out = mks(S_IF, 0, c, 0);
    if (!block_(p, &out->t)) return 0;
    if (is_kw(p, "else")) {
      next(p);
      if (is_kw(p, "if")) {
        stmt s;
        if (!stmt_(p, &s)) return 0;
        VPUSH(out->f, s);
        return 1;
      }
      return block_(p, &out->f);
    }
    return 1;
  }
  if (t.k == T_ID) {
    tok n1 = p->i + 1 < p->ts.n ? p->ts.v[p->i + 1] : EOF_TOK;
    int has_n1 = p->i + 1 < p->ts.n;
    if (has_n1 && n1.k == T_SYM && strcmp(n1.s, "=") == 0) {
      next(p);
      next(p);
      return simple(p, S_SET, t.s, out);
    }
    if (has_n1 && n1.k == T_SYM && strcmp(n1.s, "[") == 0) {
      size_t save = p->i;
      next(p);
      next(p);
      expr *i = expr_(p, 1);
      if (!i || !expect_sym(p, "]")) return 0;
      if (is_sym(p, "=")) {
        next(p);
        expr *e = expr_(p, 1);
        if (!e || !expect_sym(p, ";")) return 0;
        *out = mks(S_SETIDX, t.s, e, i);
        return 1;
      }
      p->i = save;
      return expr_stmt(p, out);
    }
  }
  return expr_stmt(p, out);
}

typedef struct { VEC(fndef) fns; block main; } prog;

static int prog_(parser *p, prog *out) {
  for (;;) {
    if (peek(p).k == T_EOF) break;
    if (is_kw(p, "fn")) {
      next(p);
      fndef f = {0, {0, 0, 0}, {0, 0, 0}};
      f.name = expect_id(p);
      if (!f.name || !expect_sym(p, "(")) return 0;
      if (!is_sym(p, ")")) {
        for (;;) {
          const char *x = expect_id(p);
          if (!x) return 0;
          VPUSH(f.params, x);
          if (is_sym(p, ",")) next(p);
          else break;
        }
      }
      if (!expect_sym(p, ")") || !block_(p, &f.body)) return 0;
      VPUSH(out->fns, f);
    } else {
      stmt s;
      if (!stmt_(p, &s)) return 0;
      VPUSH(out->main, s);
    }
  }
  return 1;
}

typedef struct arr arr;
typedef struct { int is_arr; int64_t n; arr *a; } val;
struct arr { size_t rc, n; val *v; };

static val v_int(int64_t n) { return (val){0, n, 0}; }
static val val_clone(val v) { if (v.is_arr) v.a->rc++; return v; }
static void val_drop(val v) {
  if (v.is_arr && --v.a->rc == 0) {
    for (size_t i = 0; i < v.a->n; i++) val_drop(v.a->v[i]);
    free(v.a->v);
    free(v.a);
  }
}
static arr *arr_make_mut(val *v) {
  if (v->a->rc > 1) {
    arr *c = malloc(sizeof(arr));
    c->rc = 1;
    c->n = v->a->n;
    c->v = malloc((c->n ? c->n : 1) * sizeof(val));
    for (size_t i = 0; i < c->n; i++) c->v[i] = val_clone(v->a->v[i]);
    v->a->rc--;
    v->a = c;
  }
  return v->a;
}

typedef union { val v; const fndef *f; } cell;
typedef struct { const char *key; uint64_t hash; cell c; } slot;
typedef struct { slot *s; size_t cap, len; } table;

static uint64_t hash_str(const char *k) {
  uint64_t h = 1469598103934665603ull;
  for (; *k; k++) h = (h ^ (unsigned char)*k) * 1099511628211ull;
  return h;
}
static table table_new(void) { return (table){calloc(8, sizeof(slot)), 8, 0}; }
static slot *table_find(const table *t, const char *k, uint64_t h) {
  size_t j = h & (t->cap - 1);
  while (t->s[j].key && !(t->s[j].hash == h && strcmp(t->s[j].key, k) == 0)) j = (j + 1) & (t->cap - 1);
  return &t->s[j];
}
static cell *table_get(const table *t, const char *k) {
  slot *s = table_find(t, k, hash_str(k));
  return s->key ? &s->c : 0;
}
static cell *table_slot(table *t, const char *k, int *fresh) {
  if ((t->len + 1) * 4 > t->cap * 3) {
    table n = {calloc(t->cap * 2, sizeof(slot)), t->cap * 2, t->len};
    for (size_t i = 0; i < t->cap; i++)
      if (t->s[i].key) *table_find(&n, t->s[i].key, t->s[i].hash) = t->s[i];
    free(t->s);
    *t = n;
  }
  uint64_t h = hash_str(k);
  slot *s = table_find(t, k, h);
  *fresh = !s->key;
  if (!s->key) { s->key = k; s->hash = h; t->len++; }
  return &s->c;
}
static void env_insert(table *t, const char *k, val v) {
  int fresh;
  cell *c = table_slot(t, k, &fresh);
  if (!fresh) val_drop(c->v);
  c->v = v;
}
static table env_clone(const table *t) {
  table n = {malloc(t->cap * sizeof(slot)), t->cap, t->len};
  memcpy(n.s, t->s, t->cap * sizeof(slot));
  for (size_t i = 0; i < n.cap; i++) if (n.s[i].key) n.s[i].c.v = val_clone(n.s[i].c.v);
  return n;
}
static void env_drop(table *t) {
  for (size_t i = 0; i < t->cap; i++) if (t->s[i].key) val_drop(t->s[i].c.v);
  free(t->s);
}
static void merge(table *env, table inner) {
  for (size_t i = 0; i < inner.cap; i++) {
    if (!inner.s[i].key) continue;
    cell *c = table_get(env, inner.s[i].key);
    if (c) { val_drop(c->v); c->v = inner.s[i].c.v; }
    else val_drop(inner.s[i].c.v);
  }
  free(inner.s);
}

typedef struct { table fns; VEC(char *) out; uint64_t steps; } machine;
typedef struct { int ret; val v; table env; } flow;

static int as_int(val v, int64_t *out) {
  if (v.is_arr) return failf("type error: expected int");
  *out = v.n;
  return 1;
}

static int binop(opk op, int64_t a, int64_t b, int64_t *out) {
  switch (op) {
    case O_ADD: *out = (int64_t)((uint64_t)a + (uint64_t)b); return 1;
    case O_SUB: *out = (int64_t)((uint64_t)a - (uint64_t)b); return 1;
    case O_MUL: *out = (int64_t)((uint64_t)a * (uint64_t)b); return 1;
    case O_DIV: case O_MOD: {
      if (b == 0) return failf("division by zero");
      int64_t q = a / b, r = a % b;
      if (r < 0) { if (b > 0) { q -= 1; r += b; } else { q += 1; r -= b; } }
      *out = op == O_DIV ? q : r;
      return 1;
    }
    case O_LT: *out = a < b; return 1;
    case O_GT: *out = a > b; return 1;
    case O_LE: *out = a <= b; return 1;
    case O_GE: *out = a >= b; return 1;
    case O_EQ: *out = a == b; return 1;
    case O_NE: *out = a != b; return 1;
    case O_AND: *out = a != 0 && b != 0; return 1;
    case O_OR: *out = a != 0 || b != 0; return 1;
    default: return failf("unknown operator");
  }
}

static int exec(machine *m, table env, const block *stmts, flow *out);

static int eval(machine *m, const table *env, const expr *e, val *out) {
  switch (e->k) {
    case E_LIT: *out = v_int(e->n); return 1;
    case E_VAR: {
      cell *c = table_get(env, e->name);
      if (!c) return failf("unbound variable %s", e->name);
      *out = val_clone(c->v);
      return 1;
    }
    case E_NEG: case E_NOT: {
      val v;
      int64_t n;
      if (!eval(m, env, e->a, &v) || !as_int(v, &n)) return 0;
      *out = v_int(e->k == E_NEG ? (int64_t)(0 - (uint64_t)n) : n == 0);
      return 1;
    }
    case E_BIN: {
      m->steps += 1;
      val va, vb;
      int64_t x, y, r;
      if (!eval(m, env, e->a, &va) || !as_int(va, &x)) return 0;
      if (!eval(m, env, e->b, &vb) || !as_int(vb, &y)) return 0;
      if (!binop(e->op, x, y, &r)) return 0;
      *out = v_int(r);
      return 1;
    }
    case E_ARR: {
      arr *a = malloc(sizeof(arr));
      a->rc = 1;
      a->n = e->args.n;
      a->v = malloc((a->n ? a->n : 1) * sizeof(val));
      for (size_t i = 0; i < a->n; i++) if (!eval(m, env, e->args.v[i], &a->v[i])) return 0;
      *out = (val){1, 0, a};
      return 1;
    }
    case E_IDX: {
      val xs, iv;
      int64_t k;
      if (!eval(m, env, e->a, &xs)) return 0;
      if (!xs.is_arr) return failf("type error: indexing an int");
      if (!eval(m, env, e->b, &iv) || !as_int(iv, &k)) return 0;
      size_t u = k < 0 ? 0 : (size_t)k;
      if (u >= xs.a->n) return failf("index %lld out of bounds", (long long)k);
      if (k < 0) return failf("negative index");
      *out = val_clone(xs.a->v[u]);
      val_drop(xs);
      return 1;
    }
    case E_CALL: {
      if (strcmp(e->name, "len") == 0 && e->args.n == 1) {
        val v;
        if (!eval(m, env, e->args.v[0], &v)) return 0;
        if (!v.is_arr) return failf("len of int");
        *out = v_int((int64_t)v.a->n);
        val_drop(v);
        return 1;
      }
      m->steps += 1;
      cell *fc = table_get(&m->fns, e->name);
      if (!fc) return failf("unknown function %s", e->name);
      const fndef *fd = fc->f;
      if (fd->params.n != e->args.n) return failf("arity mismatch calling %s", e->name);
      val *vals = malloc((e->args.n ? e->args.n : 1) * sizeof(val));
      for (size_t i = 0; i < e->args.n; i++) if (!eval(m, env, e->args.v[i], &vals[i])) return 0;
      table env2 = table_new();
      for (size_t i = 0; i < e->args.n; i++) env_insert(&env2, fd->params.v[i], vals[i]);
      free(vals);
      flow fl;
      if (!exec(m, env2, &fd->body, &fl)) return 0;
      if (fl.ret) *out = fl.v;
      else { env_drop(&fl.env); *out = v_int(0); }
      return 1;
    }
  }
  return 0;
}

static int exec(machine *m, table env, const block *stmts, flow *out) {
  size_t i = 0;
  while (i < stmts->n) {
    const stmt *s = &stmts->v[i];
    m->steps += 1;
    switch (s->k) {
      case S_LET: case S_SET: {
        val v;
        if (!eval(m, &env, s->e, &v)) return 0;
        env_insert(&env, s->name, v);
        break;
      }
      case S_SETIDX: {
        val v, iv;
        int64_t k;
        if (!eval(m, &env, s->e, &v)) return 0;
        if (!eval(m, &env, s->idx, &iv) || !as_int(iv, &k)) return 0;
        size_t u = k < 0 ? 0 : (size_t)k;
        cell *c = table_get(&env, s->name);
        if (c && c->v.is_arr) {
          if (u < c->v.a->n) {
            arr *a = arr_make_mut(&c->v);
            val_drop(a->v[u]);
            a->v[u] = v;
          } else return failf("index out of bounds");
        } else return failf("%s is not an array", s->name);
        break;
      }
      case S_PRINT: {
        val v;
        char buf[48];
        if (!eval(m, &env, s->e, &v)) return 0;
        if (v.is_arr) snprintf(buf, sizeof buf, "array(%zu)", v.a->n);
        else snprintf(buf, sizeof buf, "%lld", (long long)v.n);
        val_drop(v);
        char *line = dupn(buf, strlen(buf));
        VPUSH(m->out, line);
        break;
      }
      case S_EXPR: {
        val v;
        if (!eval(m, &env, s->e, &v)) return 0;
        val_drop(v);
        break;
      }
      case S_RET: {
        val v;
        if (!eval(m, &env, s->e, &v)) return 0;
        env_drop(&env);
        *out = (flow){1, v, {0, 0, 0}};
        return 1;
      }
      case S_IF: {
        val c;
        int64_t b;
        flow fl;
        if (!eval(m, &env, s->e, &c) || !as_int(c, &b)) return 0;
        if (!exec(m, env_clone(&env), b != 0 ? &s->t : &s->f, &fl)) return 0;
        if (fl.ret) { env_drop(&env); *out = fl; return 1; }
        merge(&env, fl.env);
        break;
      }
      case S_WHILE: {
        val c;
        int64_t b;
        flow fl;
        if (!eval(m, &env, s->e, &c) || !as_int(c, &b)) return 0;
        if (b != 0) {
          if (!exec(m, env_clone(&env), &s->t, &fl)) return 0;
          if (fl.ret) { env_drop(&env); *out = fl; return 1; }
          merge(&env, fl.env);
          continue;
        }
        break;
      }
    }
    i++;
  }
  *out = (flow){0, v_int(0), env};
  return 1;
}

static int run(const char *src, machine *m) {
  toks ts = {0, 0, 0};
  if (!lex(src, &ts)) return 0;
  parser p = {ts, 0};
  prog pr = {{0, 0, 0}, {0, 0, 0}};
  if (!prog_(&p, &pr)) return 0;
  m->fns = table_new();
  for (size_t k = pr.fns.n; k > 0; k--) {
    int fresh;
    table_slot(&m->fns, pr.fns.v[k - 1].name, &fresh)->f = &pr.fns.v[k - 1];
  }
  m->out.n = 0;
  m->steps = 0;
  flow fl;
  if (!exec(m, table_new(), &pr.main, &fl)) return 0;
  if (!fl.ret) env_drop(&fl.env);
  return 1;
}

static const char SIEVE[] =
  "\n"
  "fn sieve(n) {\n"
  "  let marks = [];\n"
  "  let i = 0;\n"
  "  while i <= n { marks = marks; i = i + 1; }\n"
  "  return n;\n"
  "}\n"
  "fn fib(n) { if n < 2 { return n; } return fib(n - 1) + fib(n - 2); }\n"
  "fn collatz(n) {\n"
  "  let steps = 0;\n"
  "  while n != 1 {\n"
  "    if n % 2 == 0 { n = n / 2; } else { n = 3 * n + 1; }\n"
  "    steps = steps + 1;\n"
  "  }\n"
  "  return steps;\n"
  "}\n"
  "fn gcd(a, b) { while b != 0 { let t = a % b; a = b; b = t; } return a; }\n"
  "fn sumsq(xs) {\n"
  "  let i = 0; let s = 0;\n"
  "  while i < len(xs) { s = s + xs[i] * xs[i]; i = i + 1; }\n"
  "  return s;\n"
  "}\n"
  "fn bubble(xs) {\n"
  "  let n = len(xs);\n"
  "  let i = 0;\n"
  "  while i < n {\n"
  "    let j = 0;\n"
  "    while j < n - 1 - i {\n"
  "      if xs[j] > xs[j + 1] { let t = xs[j]; xs[j] = xs[j + 1]; xs[j + 1] = t; }\n"
  "      j = j + 1;\n"
  "    }\n"
  "    i = i + 1;\n"
  "  }\n"
  "  return xs;\n"
  "}\n"
  "print fib(NFIB);\n"
  "let c = 0; let m = 0; let k = 1;\n"
  "while k <= NCOL { let s = collatz(k); if s > m { m = s; c = k; } k = k + 1; }\n"
  "print c; print m;\n"
  "print gcd(1071, 462);\n"
  "let sorted = bubble([9, 3, 7, 1, 8, 2, 6, 5, 4, 0]);\n"
  "print sumsq(sorted); print sorted[0]; print sorted[9];\n"
  "let tot = 0; let q = 1;\n"
  "while q <= NGCD { tot = tot + gcd(q * 7919, 104729 + q); q = q + 1; }\n"
  "print tot;\n"
  "";

static char *replace(const char *s, const char *from, const char *to) {
  size_t fl = strlen(from), tl = strlen(to), n = 0;
  for (const char *p = s; (p = strstr(p, from)); p += fl) n++;
  char *r = malloc(strlen(s) + n * (tl > fl ? tl - fl : 0) + 1), *w = r;
  for (const char *p = s;;) {
    const char *q = strstr(p, from);
    if (!q) { strcpy(w, p); break; }
    memcpy(w, p, (size_t)(q - p)); w += q - p;
    memcpy(w, to, tl); w += tl;
    p = q + fl;
  }
  return r;
}

int main(int argc, char **argv) {
  uint64_t n = argc > 1 ? (uint64_t)atoll(argv[1]) : 1;
  char b1[32], b2[32], b3[32];
  snprintf(b1, sizeof b1, "%llu", (unsigned long long)(14 + n));
  snprintf(b2, sizeof b2, "%llu", (unsigned long long)(300 * n));
  snprintf(b3, sizeof b3, "%llu", (unsigned long long)(1000 * n));
  char *s1 = replace(SIEVE, "NFIB", b1), *s2 = replace(s1, "NCOL", b2), *src = replace(s2, "NGCD", b3);
  machine m = {{0, 0, 0}, {0, 0, 0}, 0};
  if (!run(src, &m)) {
    printf("error: %s\n", err);
    return 1;
  }
  for (size_t i = 0; i < m.out.n; i++) printf("%s\n", m.out.v[i]);
  printf("steps=%llu\n", (unsigned long long)m.steps);
  const char *bads[6] = {"print 1 / 0;", "print x;", "let a = [1]; print a[3];", "print (1;", "fn f(a) { return a; } print f(1, 2);", "print 1 $ 2;"};
  for (int i = 0; i < 6; i++) {
    machine bm = {{0, 0, 0}, {0, 0, 0}, 0};
    if (run(bads[i], &bm)) printf("unexpected ok\n");
    else printf("error: %s\n", err);
  }
  return 0;
}
