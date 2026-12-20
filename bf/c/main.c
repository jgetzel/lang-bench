// Brainfuck interpreter: parse the program file into a tree of operations, run it on a growing tape of ints, print the
// checksum of what it printed. The design of kostya/benchmarks brainfuck/bf.c (its quiet mode), without its start/stop
// notification over a socket and its self-test; a loop runs while the cell is not 0.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef enum { OP_INC, OP_MOVE, OP_LOOP, OP_PRINT } OpType;
struct OpList;
typedef struct { OpType type; int offset; struct OpList *list; } Op;
typedef struct OpList { Op *ops; size_t cap, len; } OpList;

static void push(OpList *l, Op op) {
  if (l->len == l->cap) { l->cap = l->cap ? l->cap * 2 : 4; l->ops = realloc(l->ops, sizeof(Op) * l->cap); }
  l->ops[l->len++] = op;
}

static const char *parse(const char *s, OpList *ops) {
  char c;
  while ((c = *s++)) {
    switch (c) {
    case '+': push(ops, (Op){OP_INC, 1, NULL}); break;
    case '-': push(ops, (Op){OP_INC, -1, NULL}); break;
    case '>': push(ops, (Op){OP_MOVE, 1, NULL}); break;
    case '<': push(ops, (Op){OP_MOVE, -1, NULL}); break;
    case '.': push(ops, (Op){OP_PRINT, 0, NULL}); break;
    case '[': {
      OpList *loop = calloc(1, sizeof *loop);
      s = parse(s, loop);
      push(ops, (Op){OP_LOOP, 0, loop});
      break;
    }
    case ']': return s;
    }
  }
  return s - 1;
}

typedef struct { int *tape; size_t cap, pos; int sum1, sum2; } Machine;

static void eval(const OpList *ops, Machine *m) {
  for (size_t i = 0; i < ops->len; i++) {
    Op op = ops->ops[i];
    switch (op.type) {
    case OP_INC: m->tape[m->pos] += op.offset; break;
    case OP_MOVE:
      m->pos += op.offset;
      if (m->pos >= m->cap) {
        m->tape = realloc(m->tape, sizeof(int) * m->cap * 2);
        memset(m->tape + m->cap, 0, sizeof(int) * m->cap);
        m->cap *= 2;
      }
      break;
    case OP_LOOP: while (m->tape[m->pos] != 0) eval(op.list, m); break;
    case OP_PRINT:
      m->sum1 = (m->sum1 + m->tape[m->pos]) % 255;
      m->sum2 = (m->sum2 + m->sum1) % 255;
      break;
    }
  }
}

int main(int argc, char **argv) {
  if (argc < 2) { fprintf(stderr, "usage: bf FILE\n"); return 1; }
  FILE *f = fopen(argv[1], "rb");
  if (!f) { perror(argv[1]); return 1; }
  fseek(f, 0, SEEK_END);
  long size = ftell(f);
  rewind(f);
  char *code = calloc(size + 1, 1);
  if (fread(code, 1, size, f) != (size_t)size) { perror(argv[1]); return 1; }
  OpList ops = {0};
  parse(code, &ops);
  Machine m = {calloc(1, sizeof(int)), 1, 0, 0, 0};
  eval(&ops, &m);
  printf("Output checksum: %d\n", (m.sum2 << 8) | m.sum1);
  return 0;
}
