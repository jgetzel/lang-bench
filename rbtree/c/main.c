// Red-black tree: N insertions, then a fold. The insertion of Koka's test/bench/haskell/rbtree.hs (ins, balance1, balance2),
// written as a C programmer owns a tree: nodes are relinked and recoloured in place, one malloc per key. (Koka's C++ uses std::map.)
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>

typedef struct Node { struct Node *left, *right; long key; bool red, val; } Node;

static bool is_red(const Node *t) { return t && t->red; }

// p: a black node whose left child was replaced by n
static Node *balance1(Node *p, Node *n) {
  if (!n) return NULL;
  if (is_red(n->left)) { n->left->red = false; p->left = n->right; n->right = p; n->red = true; return n; }
  if (is_red(n->right)) {
    Node *b = n->right;
    n->right = b->left; n->red = false;
    p->left = b->right;
    b->left = n; b->right = p; b->red = true;
    return b;
  }
  n->red = true; p->left = n; return p;
}

// p: a black node whose right child was replaced by n
static Node *balance2(Node *p, Node *n) {
  if (!n) return NULL;
  if (is_red(n->left)) {
    Node *a = n->left;
    p->right = a->left;
    n->left = a->right; n->red = false;
    a->left = p; a->right = n; a->red = true;
    return a;
  }
  if (is_red(n->right)) { n->right->red = false; p->right = n->left; n->left = p; n->red = true; return n; }
  n->red = true; p->right = n; return p;
}

static Node *ins(Node *t, long kx, bool vx) {
  if (!t) {
    t = malloc(sizeof *t);
    t->left = t->right = NULL; t->key = kx; t->red = true; t->val = vx;
    return t;
  }
  if (kx < t->key) {
    if (!t->red && is_red(t->left)) return balance1(t, ins(t->left, kx, vx));
    t->left = ins(t->left, kx, vx);
  } else if (t->key < kx) {
    if (!t->red && is_red(t->right)) return balance2(t, ins(t->right, kx, vx));
    t->right = ins(t->right, kx, vx);
  } else t->val = vx;
  return t;
}

static Node *insert(Node *t, long k, bool v) {
  bool red = is_red(t);
  t = ins(t, k, v);
  if (red) t->red = false;
  return t;
}

static long fold(long (*f)(long, bool, long), const Node *t, long b) {
  if (!t) return b;
  return fold(f, t->right, f(t->key, t->val, fold(f, t->left, b)));
}

static long count_true(long k, bool v, long r) { (void)k; return v ? r + 1 : r; }

int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 4200000;
  Node *m = NULL;
  while (n > 0) { n--; m = insert(m, n, n % 10 == 0); }
  printf("%ld\n", fold(count_true, m, 0));
  return 0;
}
