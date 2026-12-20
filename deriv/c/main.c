// Symbolic derivative. Ported from Koka's test/bench/cpp/deriv.cpp (C++ classes become one tagged struct); like it, nothing is freed.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef enum { Val, Var, Add, Mul, Pow, Ln } Kind;
typedef struct Expr {
  Kind kind;
  union {
    long value;
    const char *name;
    struct { const struct Expr *left, *right; };  // Ln: left only
  };
} Expr;

static const Expr *val(long v) { Expr *e = malloc(sizeof *e); e->kind = Val; e->value = v; return e; }
static const Expr *var(const char *n) { Expr *e = malloc(sizeof *e); e->kind = Var; e->name = n; return e; }
static const Expr *bin(Kind k, const Expr *l, const Expr *r) { Expr *e = malloc(sizeof *e); e->kind = k; e->left = l; e->right = r; return e; }

static long pown(long x, long n) {
  if (n == 0) return 1;
  if (n == 1) return x;
  long y = pown(x, n / 2);
  return y * y * (n % 2 == 0 ? 1 : x);
}

static const Expr *add(const Expr *x, const Expr *y) {
  if (x->kind == Val && y->kind == Val) return val(x->value + y->value);
  if (x->kind == Val && x->value == 0) return y;
  if (y->kind == Val && y->value == 0) return x;
  if (y->kind == Val) return add(y, x);
  if (x->kind == Val && y->kind == Add && y->left->kind == Val) return add(val(x->value + y->left->value), y->right);
  if (y->kind == Add && y->left->kind == Val) return add(y->left, add(x, y->right));
  if (x->kind == Add) return add(x->left, add(x->right, y));
  return bin(Add, x, y);
}

static const Expr *mul(const Expr *x, const Expr *y) {
  if (x->kind == Val && y->kind == Val) return val(x->value * y->value);
  if (x->kind == Val && x->value == 0) return val(0);
  if (y->kind == Val && y->value == 0) return val(0);
  if (x->kind == Val && x->value == 1) return y;
  if (y->kind == Val && y->value == 1) return x;
  if (y->kind == Val) return mul(y, x);
  if (x->kind == Val && y->kind == Mul && y->left->kind == Val) return mul(val(x->value * y->left->value), y->right);
  if (y->kind == Mul && y->left->kind == Val) return mul(y->left, mul(x, y->right));
  if (x->kind == Mul) return mul(x->left, mul(x->right, y));
  return bin(Mul, x, y);
}

static const Expr *powr(const Expr *x, const Expr *y) {
  if (x->kind == Val && y->kind == Val) return val(pown(x->value, y->value));
  if (y->kind == Val && y->value == 0) return val(1);
  if (y->kind == Val && y->value == 1) return x;
  if (x->kind == Val && x->value == 0) return val(0);
  return bin(Pow, x, y);
}

static const Expr *ln(const Expr *n) {
  if (n->kind == Val && n->value == 1) return val(0);
  return bin(Ln, n, NULL);
}

static const Expr *d(const char *x, const Expr *e) {
  switch (e->kind) {
  case Val: return val(0);
  case Var: return val(strcmp(e->name, x) == 0 ? 1 : 0);
  case Add: return add(d(x, e->left), d(x, e->right));
  case Mul: return add(mul(e->left, d(x, e->right)), mul(e->right, d(x, e->left)));
  case Pow: {
    const Expr *f = e->left, *g = e->right;
    return mul(powr(f, g), add(mul(mul(g, d(x, f)), powr(f, val(-1))), mul(ln(f), d(x, g))));
  }
  default: return mul(d(x, e->left), powr(e->left, val(-1)));
  }
}

static long count(const Expr *e) {
  switch (e->kind) {
  case Val: case Var: return 1;
  case Ln: return count(e->left);
  default: return count(e->left) + count(e->right);
  }
}

int main(int argc, char **argv) {
  int n = argc > 1 ? atoi(argv[1]) : 10;
  const Expr *x = var("x");
  const Expr *f = powr(x, x);
  for (int i = 1; i <= n; i++) {
    f = d("x", f);
    printf("%d count: %ld\n", i, count(f));
  }
  return 0;
}
