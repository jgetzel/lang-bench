#include <lean/lean.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
static inline uint64_t now_ns(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return (uint64_t)t.tv_sec * 1000000000ull + t.tv_nsec; }
static lean_object* mk(int d, uint64_t* c) {
  if (d == 0) return lean_box(0);
  lean_object* n = lean_alloc_ctor(0, 2, 8);
  lean_ctor_set(n, 0, lean_box(0)); lean_ctor_set(n, 1, lean_box(0));
  lean_ctor_set(n, 0, mk(d - 1, c)); lean_ctor_set(n, 1, mk(d - 1, c));
  lean_ctor_set_uint64(n, 16, (*c)++); return n;
}
static uint64_t sum_counted(lean_object* n) {
  if (lean_is_scalar(n)) return 0;
  lean_object* l = lean_ctor_get(n, 0); lean_object* r = lean_ctor_get(n, 1);
  lean_inc(l); lean_inc(r);
  uint64_t s = lean_ctor_get_uint64(n, 16) + sum_counted(l) + sum_counted(r);
  lean_dec(l); lean_dec(r); return s;
}
static uint64_t sum_borrowed(lean_object* n) {
  if (lean_is_scalar(n)) return 0;
  return lean_ctor_get_uint64(n, 16) + sum_borrowed(lean_ctor_get(n, 0)) + sum_borrowed(lean_ctor_get(n, 1));
}
enum { COUNTED, BORROWED };
static lean_object* world; static int mode; static int reps = 2;
static uint64_t sums[64];
static void* rd(void* p) { long t = (long)p; uint64_t s = 0; for (int i = 0; i < reps; i++) s += mode == COUNTED ? sum_counted(world) : sum_borrowed(world); sums[t] = s; return 0; }
static uint64_t run_read(int T, uint64_t* sum) {
  pthread_t th[64]; uint64_t t0 = now_ns();
  for (long t = 0; t < T; t++) pthread_create(&th[t], 0, rd, (void*)t);
  for (int t = 0; t < T; t++) pthread_join(th[t], 0);
  uint64_t e = now_ns() - t0; *sum = sums[0]; for (int t = 1; t < T; t++) if (sums[t] != sums[0]) { fprintf(stderr, "sum mismatch\n"); exit(1); } return e;
}
static lean_object* bump(lean_object* n) {
  if (lean_is_scalar(n)) return n;
  lean_object *l = lean_ctor_get(n, 0), *r = lean_ctor_get(n, 1);
  lean_object* m;
  if (lean_is_exclusive(n)) m = n;
  else { m = lean_alloc_ctor(0, 2, 8); lean_ctor_set_uint64(m, 16, lean_ctor_get_uint64(n, 16)); lean_inc(l); lean_inc(r); lean_dec_ref(n); }
  lean_ctor_set(m, 0, bump(l)); lean_ctor_set(m, 1, bump(r)); lean_ctor_set_uint64(m, 16, lean_ctor_get_uint64(m, 16) + 1);
  return m;
}
#define MAXJ 1024
static lean_object** slots[MAXJ]; static int nj; static _Atomic int next_job;
static void* hw(void* p) { for (;;) { int j = atomic_fetch_add(&next_job, 1); if (j >= nj) return 0; *slots[j] = bump(*slots[j]); } }
static void collect(lean_object** slot, int d, int cut) {
  if (d == cut) { slots[nj++] = slot; return; }
  lean_object* n = *slot; collect(lean_ctor_obj_cptr(n), d + 1, cut); collect(lean_ctor_obj_cptr(n) + 1, d + 1, cut);
}
static lean_object* task_fn(lean_object* t, lean_object* unit) { (void)unit; return bump(t); }
static uint64_t run_pthread_handoff(int T, lean_object** root, int cut) {
  nj = 0; collect(root, 0, cut); atomic_store(&next_job, 0);
  pthread_t th[64]; uint64_t t0 = now_ns();
  for (int t = 0; t < T; t++) pthread_create(&th[t], 0, hw, 0);
  for (int t = 0; t < T; t++) pthread_join(th[t], 0);
  return now_ns() - t0;
}
static uint64_t run_task_handoff(lean_object** root, int cut, uint64_t* mark_ns) {
  nj = 0; collect(root, 0, cut); lean_object* tasks[MAXJ];
  uint64_t t0 = now_ns(); *mark_ns = 0;
  for (int j = 0; j < nj; j++) {
    lean_object* c = lean_alloc_closure((void*)task_fn, 2, 1); lean_closure_set(c, 0, *slots[j]);
    tasks[j] = lean_task_spawn(c, lean_box(0));
  }
  for (int j = 0; j < nj; j++) { lean_object* v = lean_task_get(tasks[j]); lean_inc(v); *slots[j] = v; lean_dec(tasks[j]); }
  return now_ns() - t0;
}
static int cmp(const void* a, const void* b) { uint64_t x = *(uint64_t*)a, y = *(uint64_t*)b; return x < y ? -1 : x > y; }
int main(int argc, char** argv) {
  int D = atoi(argv[1]), T = atoi(argv[2]), R = atoi(argv[3]);
  lean_init_task_manager_using(T);
  uint64_t c = 0, sum, best, e, nodes = (1ull << D) - 1;
  const char* names[] = {"read-st-counted", "read-mt-counted", "read-persistent-counted", "read-borrowed"};
  for (int v = 0; v < 4; v++) {
    if (v == 0 && T != 1) continue;
    c = 0; world = mk(D, &c); mode = v == 3 ? BORROWED : COUNTED;
    uint64_t t_mark = 0;
    if (v == 1) { uint64_t t0 = now_ns(); lean_mark_mt(world); t_mark = now_ns() - t0; }
    if (v == 2) { uint64_t t0 = now_ns(); lean_mark_persistent(world); t_mark = now_ns() - t0; }
    uint64_t ts[R]; for (int r = 0; r < R; r++) ts[r] = run_read(T, &sum);
    qsort(ts, R, 8, cmp); best = ts[0];
    printf("%s\t%d\t%llu\t%llu\t%llu\tmark_ns=%llu\n", names[v], T, (unsigned long long)best, (unsigned long long)(sum), (unsigned long long)(ts[R - 1]), (unsigned long long)t_mark);
    if (v == 0 || v == 3) { lean_dec(world); }
  }
  int cut = 6;
  for (int v = 0; v < 2; v++) {
    uint64_t ts[R], mk_ns[R];
    for (int r = 0; r < R; r++) {
      c = 0; lean_object* root = mk(D, &c); uint64_t m = 0;
      ts[r] = v == 0 ? run_pthread_handoff(T, &root, cut) : run_task_handoff(&root, cut, &m);
      uint64_t s = sum_borrowed(root); uint64_t expect = (nodes * (nodes - 1)) / 2 + nodes - ((1ull << cut) - 1);
      if (s != expect) { fprintf(stderr, "handoff checksum %llu != %llu\n", (unsigned long long)s, (unsigned long long)expect); exit(1); }
      mk_ns[r] = lean_is_exclusive(*slots[0]);
      if (v == 0) lean_dec(root);
      else lean_dec(root);
    }
    uint64_t excl = mk_ns[R - 1]; qsort(ts, R, 8, cmp);
    printf("%s\t%d\t%llu\t%llu\t%llu\texclusive_after=%llu\n", v == 0 ? "handoff-unique-pthreads" : "handoff-lean-task", T, (unsigned long long)ts[0], (unsigned long long)0, (unsigned long long)ts[R - 1], (unsigned long long)excl);
  }
  return 0;
}
