#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <lean/lean.h>
typedef lean_object *(*tick_t)(lean_object *);
typedef lean_object *(*init_t)(uint32_t);
typedef double (*sum_t)(lean_object *);
typedef lean_object *(*mkfn_t)(double);
void lean_initialize_runtime_module(void);
extern lean_object *initialize_Init(uint8_t, lean_object *);
typedef lean_object *(*modinit_t)(uint8_t, lean_object *);
static struct { void *h; tick_t tick; sum_t sum; init_t init; mkfn_t mkfn; const char *layout; int ver; } gp;
#define SUM(s) (lean_inc(s), gp.sum(s))
static double now_ms(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1e3 + t.tv_nsec / 1e6; }
static int load(const char *dir, int v) {
  char path[512]; snprintf(path, sizeof path, "%s/gp%d.so", dir, v);
  double t0 = now_ms();
  void *h = dlopen(path, RTLD_NOW | RTLD_LOCAL);
  if (!h) { fprintf(stderr, "reload: dlopen %s failed: %s\n", path, dlerror()); return 1; }
  const char *nm = "initialize_Gameplay";
  modinit_t mi = (modinit_t)dlsym(h, nm);
  const char *layout = (const char *)dlsym(h, "gp_layout_sig");
  if (!mi || !layout) { fprintf(stderr, "reload: %s lacks %s or gp_layout_sig\n", path, nm); dlclose(h); return 1; }
  if (gp.layout && strcmp(gp.layout, layout) != 0) {
    fprintf(stderr, "reload: REFUSED v%d: state layout changed\n  old: %s\n  new: %s\n", v, gp.layout, layout);
    dlclose(h); return 1;
  }
  lean_object *r = mi(1, lean_io_mk_world());
  if (lean_io_result_is_error(r)) { fprintf(stderr, "reload: initializer of v%d failed\n", v); dlclose(h); return 1; }
  lean_dec_ref(r);
  tick_t tick = (tick_t)dlsym(h, "gp_tick"); init_t init = (init_t)dlsym(h, "gp_init"); sum_t sum = (sum_t)dlsym(h, "gp_sum");
  if (!tick || !init || !sum) { fprintf(stderr, "reload: v%d lacks an entry point\n", v); dlclose(h); return 1; }
  void *old = gp.h;
  gp.mkfn = (mkfn_t)dlsym(h, "gp_mkfn"); gp.h = h; gp.tick = tick; gp.sum = sum; gp.init = init; gp.layout = layout; gp.ver = v;
  if (old && getenv("HR_CLOSE")) dlclose(old);
  printf("reload v%d ok load_ms=%.3f\n", v, now_ms() - t0);
  return 0;
}
int main(int argc, char **argv) {
  setvbuf(stdout, NULL, _IOLBF, 0);
  int start = getenv("HR_START") ? atoi(getenv("HR_START")) : 1;
  const char *dir = argv[1]; uint32_t n = atoi(argv[2]); int frames = atoi(argv[3]);
  lean_initialize_runtime_module(); lean_set_exit_on_panic(1);
  lean_object *r = initialize_Init(1, lean_io_mk_world()); lean_dec_ref(r);
  lean_io_mark_end_initialization();
  if (load(dir, start)) return 1;
  lean_object *opt = gp.mkfn(3.0), *fn = lean_ctor_get(opt, 0); lean_inc(fn);
  lean_object *st = gp.init(n);
  for (int f = 0; f < frames; f++) {
    for (int a = 4; a < argc; a++) {
      int at, v; if (sscanf(argv[a], "%d:%d", &at, &v) == 2 && at == f) {
        printf("frame %d before reload sum=%.3f\n", f, SUM(st));
        load(dir, v);
        lean_inc(fn); printf("closure made by v1 applied to 1.0 = %.1f (v1 gives 3.0, v2 would give 6.0)\n", lean_unbox_float(lean_apply_1(fn, lean_box_float(1.0))));
        printf("frame %d after reload sum=%.3f ver=%d\n", f, SUM(st), gp.ver);
      }
    }
    st = gp.tick(st);
  }
  printf("end ver=%d sum=%.3f size=%zu\n", gp.ver, SUM(st), lean_array_size(st));
  return 0;
}
