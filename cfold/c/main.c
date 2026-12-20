// Constant folding: build an expression of depth N, reassociate it to the right, fold constants, evaluate before and after.
// Ported from Koka's test/bench/haskell/cfold.hs. The program owns the one expression, so reassoc and const_folding relink
// and overwrite its nodes in place; a node that drops out is freed.
#include <stdio.h>
#include <stdlib.h>

typedef enum { Var, Val, Add, Mul } Kind;
typedef struct Expr { Kind kind; long v; struct Expr *l, *r; } Expr;

static Expr *mk(Kind k, long v, Expr *l, Expr *r) { Expr *e = malloc(sizeof *e); e->kind = k; e->v = v; e->l = l; e->r = r; return e; }

static Expr *mk_expr(long n, long v) {
  if (n == 0) return v == 0 ? mk(Var, 1, NULL, NULL) : mk(Val, v, NULL, NULL);
  return mk(Add, 0, mk_expr(n - 1, v + 1), mk_expr(n - 1, v > 1 ? v - 1 : 0));
}

// e1's right spine of k nodes with e2 hung at its end; `spare` is the k node that joins them
static Expr *append(Kind k, Expr *spare, Expr *e1, Expr *e2) {
  Expr **p = &e1;
  while ((*p)->kind == k) p = &(*p)->r;
  spare->l = *p; spare->r = e2; *p = spare;
  return e1;
}

static Expr *reassoc(Expr *e) {
  if (e->kind != Add && e->kind != Mul) return e;
  Expr *l = reassoc(e->l), *r = reassoc(e->r);
  return append(e->kind, e, l, r);
}

static Expr *const_folding(Expr *e) {
  if (e->kind != Add && e->kind != Mul) return e;
  Kind k = e->kind;
  Expr *a = e->l = const_folding(e->l), *b = e->r = const_folding(e->r);
  if (a->kind != Val) return e;
#define OP(x, y) (k == Add ? (x) + (y) : (x) * (y))
  if (b->kind == Val) { e->kind = Val; e->v = OP(a->v, b->v); free(a); free(b); return e; }
  if (b->kind == k && b->r->kind == Val) { a->v = OP(a->v, b->r->v); e->r = b->l; free(b->r); free(b); return e; }
  if (b->kind == k && b->l->kind == Val) { a->v = OP(a->v, b->l->v); e->r = b->r; free(b->l); free(b); return e; }
  return e;
}

static long eval(const Expr *e) {
  switch (e->kind) {
  case Var: return 0;
  case Val: return e->v;
  case Add: return eval(e->l) + eval(e->r);
  default: return eval(e->l) * eval(e->r);
  }
}

int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 20;
  Expr *e = mk_expr(n, 1);
  long v1 = eval(e);
  long v2 = eval(const_folding(reassoc(e)));
  printf("%ld %ld\n", v1, v2);
  return 0;
}
