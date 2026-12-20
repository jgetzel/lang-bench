#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>

typedef enum { PUSH, LOAD, STORE, ADD, SUB, MUL, LT, EQ, JMP, JZ, PRINT, HALT } opcode;
typedef struct { opcode op; int64_t arg; } instr;

typedef enum { LIT, VAR, BIN } expr_tag;
typedef struct expr {
  expr_tag tag;
  int64_t n;
  const char *name;
  char op;
  struct expr *a, *b;
} expr;

typedef enum { ASSIGN, WHILE, IF, SPRINT } stmt_tag;
typedef struct stmt stmt;
typedef struct { stmt *data; size_t len; } block;
struct stmt {
  stmt_tag tag;
  const char *name;
  expr *e;
  block body, orelse;
};

typedef struct { instr *data; size_t len, cap; } code_vec;
typedef struct { const char *name; size_t slot; } var_entry;
typedef struct { code_vec code; var_entry *vars; size_t nvars, vcap; } compiler;

static size_t emit(compiler *c, instr i) {
  if (c->code.len == c->code.cap) {
    c->code.cap = c->code.cap ? c->code.cap * 2 : 16;
    c->code.data = realloc(c->code.data, c->code.cap * sizeof(instr));
  }
  c->code.data[c->code.len] = i;
  return c->code.len++;
}

static size_t slot_of(compiler *c, const char *x) {
  for (size_t i = 0; i < c->nvars; i++)
    if (strcmp(c->vars[i].name, x) == 0) return c->vars[i].slot;
  if (c->nvars == c->vcap) {
    c->vcap = c->vcap ? c->vcap * 2 : 8;
    c->vars = realloc(c->vars, c->vcap * sizeof(var_entry));
  }
  size_t k = c->nvars;
  c->vars[c->nvars++] = (var_entry){strdup(x), k};
  return k;
}

static void patch(compiler *c, size_t at, size_t t) {
  if (c->code.data[at].op == JMP || c->code.data[at].op == JZ) c->code.data[at].arg = (int64_t)t;
}

static void comp_expr(compiler *c, const expr *e) {
  switch (e->tag) {
    case LIT: emit(c, (instr){PUSH, e->n}); break;
    case VAR: emit(c, (instr){LOAD, (int64_t)slot_of(c, e->name)}); break;
    case BIN:
      comp_expr(c, e->a);
      comp_expr(c, e->b);
      emit(c, (instr){e->op == '+' ? ADD : e->op == '-' ? SUB : e->op == '*' ? MUL : e->op == '<' ? LT : EQ, 0});
      break;
  }
}

static void comp_stmt(compiler *c, const stmt *s);
static void comp_block(compiler *c, block b) { for (size_t i = 0; i < b.len; i++) comp_stmt(c, &b.data[i]); }

static void comp_stmt(compiler *c, const stmt *s) {
  switch (s->tag) {
    case ASSIGN:
      comp_expr(c, s->e);
      emit(c, (instr){STORE, (int64_t)slot_of(c, s->name)});
      break;
    case SPRINT:
      comp_expr(c, s->e);
      emit(c, (instr){PRINT, 0});
      break;
    case WHILE: {
      size_t top = c->code.len;
      comp_expr(c, s->e);
      size_t j = emit(c, (instr){JZ, 0});
      comp_block(c, s->body);
      emit(c, (instr){JMP, (int64_t)top});
      patch(c, j, c->code.len);
      break;
    }
    case IF: {
      comp_expr(c, s->e);
      size_t j = emit(c, (instr){JZ, 0});
      comp_block(c, s->body);
      size_t j2 = emit(c, (instr){JMP, 0});
      patch(c, j, c->code.len);
      comp_block(c, s->orelse);
      patch(c, j2, c->code.len);
      break;
    }
  }
}

static compiler compile(block prog) {
  compiler c = {{0, 0, 0}, 0, 0, 0};
  comp_block(&c, prog);
  emit(&c, (instr){HALT, 0});
  return c;
}

typedef struct { size_t pc; int64_t *stack; size_t sp, scap; int64_t *regs; int64_t out; uint64_t steps; } vm_t;

static void push(vm_t *vm, int64_t v) {
  if (vm->sp == vm->scap) {
    vm->scap = vm->scap ? vm->scap * 2 : 16;
    vm->stack = realloc(vm->stack, vm->scap * sizeof(int64_t));
  }
  vm->stack[vm->sp++] = v;
}
static int64_t pop(vm_t *vm) { return vm->stack[--vm->sp]; }

static int64_t rem_euclid(int64_t a, int64_t m) { int64_t r = a % m; return r < 0 ? r + m : r; }

static vm_t run(const instr *code, size_t nregs) {
  vm_t vm = {0, 0, 0, 0, calloc(nregs ? nregs : 1, sizeof(int64_t)), 0, 0};
  for (uint64_t i = 0; i < 400000000ull; i++) {
    vm.steps += 1;
    instr in = code[vm.pc];
    switch (in.op) {
      case PUSH: push(&vm, in.arg); vm.pc += 1; break;
      case LOAD: push(&vm, vm.regs[in.arg]); vm.pc += 1; break;
      case STORE: vm.regs[in.arg] = pop(&vm); vm.pc += 1; break;
      case ADD: case SUB: case MUL: case LT: case EQ: {
        int64_t b = pop(&vm), a = pop(&vm), r;
        switch (in.op) {
          case ADD: r = (int64_t)((uint64_t)a + (uint64_t)b); break;
          case SUB: r = (int64_t)((uint64_t)a - (uint64_t)b); break;
          case MUL: r = (int64_t)((uint64_t)a * (uint64_t)b); break;
          case LT: r = a < b; break;
          default: r = a == b; break;
        }
        push(&vm, r);
        vm.pc += 1;
        break;
      }
      case JMP: vm.pc = (size_t)in.arg; break;
      case JZ: { int64_t v = pop(&vm); vm.pc = v == 0 ? (size_t)in.arg : vm.pc + 1; break; }
      case PRINT: { int64_t v = pop(&vm); vm.out = rem_euclid(vm.out * 31 + v, 1000000007); vm.pc += 1; break; }
      case HALT: goto done;
    }
  }
done:
  return vm;
}

static expr *mk(expr e) { expr *p = malloc(sizeof(expr)); *p = e; return p; }
static expr *lit(int64_t n) { return mk((expr){LIT, n, 0, 0, 0, 0}); }
static expr *var(const char *x) { return mk((expr){VAR, 0, x, 0, 0, 0}); }
static expr *bin(char op, expr *a, expr *b) { return mk((expr){BIN, 0, 0, op, a, b}); }
static stmt assign(const char *x, expr *e) { return (stmt){ASSIGN, x, e, {0, 0}, {0, 0}}; }
static stmt print(expr *e) { return (stmt){SPRINT, 0, e, {0, 0}, {0, 0}}; }
static block blk(size_t n, const stmt *ss) {
  block b = {malloc((n ? n : 1) * sizeof(stmt)), n};
  for (size_t i = 0; i < n; i++) b.data[i] = ss[i];
  return b;
}
#define BLOCK(...) blk(sizeof((stmt[]){__VA_ARGS__}) / sizeof(stmt), (stmt[]){__VA_ARGS__})
#define EMPTY blk(0, 0)
static stmt while_(expr *c, block body) { return (stmt){WHILE, 0, c, body, {0, 0}}; }
static stmt if_(expr *c, block t, block e) { return (stmt){IF, 0, c, t, e}; }

static block sum_prog(int64_t n) {
  return BLOCK(
    assign("i", lit(0)),
    assign("s", lit(0)),
    while_(bin('<', var("i"), lit(n)), BLOCK(
      assign("s", bin('+', var("s"), bin('*', var("i"), var("i")))),
      if_(bin('<', var("s"), lit(1000000)), EMPTY, BLOCK(assign("s", bin('-', var("s"), lit(999983))))),
      assign("i", bin('+', var("i"), lit(1))))),
    print(var("s")));
}

static block fib_prog(int64_t n) {
  return BLOCK(
    assign("a", lit(0)),
    assign("b", lit(1)),
    assign("k", lit(0)),
    while_(bin('<', var("k"), lit(n)), BLOCK(
      assign("t", bin('+', var("a"), var("b"))),
      if_(bin('<', var("t"), lit(1000000007)), EMPTY, BLOCK(assign("t", bin('-', var("t"), lit(1000000007))))),
      assign("a", var("b")),
      assign("b", var("t")),
      print(var("a")),
      assign("k", bin('+', var("k"), lit(1))))));
}

static block nested_prog(int64_t m) {
  return BLOCK(
    assign("i", lit(0)),
    assign("c", lit(0)),
    while_(bin('<', var("i"), lit(m)), BLOCK(
      assign("j", lit(0)),
      while_(bin('<', var("j"), lit(40)), BLOCK(
        if_(bin('<', bin('*', var("j"), var("j")), var("i")),
            BLOCK(assign("c", bin('+', var("c"), lit(1)))), EMPTY),
        assign("j", bin('+', var("j"), lit(1))))),
      assign("i", bin('+', var("i"), lit(1))))),
    print(var("c")));
}

int main(int argc, char **argv) {
  int64_t n = argc > 1 ? atoll(argv[1]) : 300000;
  int64_t h = 7;
  uint64_t steps = 0;
  block progs[3] = {sum_prog(n), fib_prog(n), nested_prog(n / 20)};
  for (int p = 0; p < 3; p++) {
    compiler c = compile(progs[p]);
    vm_t vm = run(c.code.data, c.nvars);
    int64_t rsum = 0;
    for (size_t i = 0; i < c.nvars; i++) rsum += vm.regs[i];
    h = rem_euclid(h * 131 + vm.out + rsum, 1000000007);
    steps += vm.steps;
  }
  printf("%lld %llu\n", (long long)h, (unsigned long long)steps);
  return 0;
}
