// n-queens with lists: all solutions, built row by row as cons lists that share their tails. Ported from Koka's
// test/bench/haskell/nqueens.hs. The lists share cells, so nothing is freed (as in Koka's C++ version of deriv).
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>

typedef struct Ints { long head; const struct Ints *tail; } Ints;         // a solution
typedef struct Solns { const Ints *head; const struct Solns *tail; } Solns;

static const Ints *cons(long h, const Ints *t) { Ints *c = malloc(sizeof *c); c->head = h; c->tail = t; return c; }
static const Solns *cons_soln(const Ints *h, const Solns *t) { Solns *c = malloc(sizeof *c); c->head = h; c->tail = t; return c; }

static bool safe(long queen, long diag, const Ints *xs) {
  for (; xs; xs = xs->tail, diag++) {
    long q = xs->head;
    if (queen == q || queen == q + diag || queen == q - diag) return false;
  }
  return true;
}

static const Solns *append_safe(long k, const Ints *soln, const Solns *solns) {
  for (; k > 0; k--)
    if (safe(k, 1, soln)) solns = cons_soln(cons(k, soln), solns);
  return solns;
}

static const Solns *extend(long n, const Solns *acc, const Solns *solns) {
  for (; solns; solns = solns->tail) acc = append_safe(n, solns->head, acc);
  return acc;
}

static const Solns *find_solutions(long n, long k) {
  if (k == 0) return cons_soln(NULL, NULL);
  return extend(n, NULL, find_solutions(n, k - 1));
}

int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 13;
  long len = 0;
  for (const Solns *s = find_solutions(n, n); s; s = s->tail) len++;
  printf("%ld\n", len);
  return 0;
}
