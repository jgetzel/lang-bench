#include "../common.h"
enum { LIT, VAR, ADD, MUL, IFZ, LET, CALL };
typedef struct Expr { int tag; u64 n; struct Expr *a, *b, *c; } Expr;
typedef struct Env { u64 k, v; struct Env* next; } Env;
static Expr* mk(int tag, u64 n, Expr* a, Expr* b, Expr* c) { Expr* e = malloc(sizeof *e); e->tag = tag; e->n = n; e->a = a; e->b = b; e->c = c; return e; }
static Expr *fbody; static Env* cap;
static u64 look(const Env* e, u64 k) { for (; e; e = e->next) if (e->k == k) return e->v; return 0; }
static Env* push(u64 k, u64 v, Env* next) { Env* e = malloc(sizeof *e); e->k = k; e->v = v; e->next = next; return e; }
static u64 eval(const Env* env, const Expr* e) {
  switch (e->tag) {
    case LIT: return e->n;
    case VAR: return look(env, e->n);
    case ADD: return eval(env, e->a) + eval(env, e->b);
    case MUL: return eval(env, e->a) * eval(env, e->b);
    case IFZ: return eval(env, e->a) == 0 ? eval(env, e->b) : eval(env, e->c);
    case LET: { Env* n = push(e->n, eval(env, e->a), (Env*)env); u64 r = eval(n, e->b); free(n); return r; }
    default: { Env* n = push(100, eval(env, e->a), cap); u64 r = eval(n, fbody); free(n); return r; }
  }
}
int main(int argc, char** argv) {
  if (argc < 4) { fprintf(stderr, "usage: scopes MODE REPS DEPTH\n"); return 2; }
  size_t reps = strtoul(argv[2], 0, 10), depth = strtoul(argv[3], 0, 10);
  fbody = mk(IFZ, 0, mk(VAR, 100, 0, 0, 0), mk(VAR, 0, 0, 0, 0),
    mk(LET, 101, mk(ADD, 0, mk(VAR, 1, 0, 0, 0), mk(MUL, 0, mk(VAR, 100, 0, 0, 0), mk(VAR, 5, 0, 0, 0), 0), 0),
      mk(ADD, 0, mk(ADD, 0, mk(VAR, 101, 0, 0, 0), mk(VAR, 20, 0, 0, 0), 0),
        mk(CALL, 0, mk(ADD, 0, mk(VAR, 100, 0, 0, 0), mk(LIT, ~0ull, 0, 0, 0), 0), 0, 0), 0), 0));
  for (u64 k = 0; k < 24; k++) cap = push(k, k * 7 + 3, cap);
  u64 acc = 0;
  for (size_t r = 0; r < reps; r++) {
    Expr* top = mk(CALL, 0, mk(LIT, depth + r % 5, 0, 0, 0), 0, 0);
    acc = fnv(acc, eval(cap, top));
    free(top->a); free(top);
  }
  printf("%llu\n", (unsigned long long)acc);
  return 0;
}
