#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <lean/lean.h>
static double now_ms(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1e3 + t.tv_nsec / 1e6; }
void lean_initialize_runtime_module(void);
extern lean_object *initialize_Init(uint8_t, lean_object *);
typedef lean_object *(*modinit_t)(uint8_t, lean_object *);
int main(int argc, char **argv) {
  uint32_t n = atoi(argv[2]); int frames = atoi(argv[3]); const char *mode = argv[4];
  lean_initialize_runtime_module(); lean_object *r = initialize_Init(1, lean_io_mk_world()); lean_dec_ref(r);
  double t0 = now_ms(); void *h = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL); if (!h) { fprintf(stderr, "%s\n", dlerror()); return 1; }
  r = ((modinit_t)dlsym(h, "initialize_GameLib"))(1, lean_io_mk_world()); lean_dec_ref(r);
  printf("dlopen+initializer ms=%.3f\n", now_ms() - t0);
  lean_io_mark_end_initialization();
  lean_object *(*init)(uint32_t) = dlsym(h, "gw_init"); lean_object *(*step)(uint32_t, uint32_t, uint32_t, lean_object *) = dlsym(h, "gw_step");
  uint64_t (*touch)(lean_object *) = dlsym(h, "gw_touch"); lean_object *(*rt)(lean_object *) = dlsym(h, "gw_roundtrip");
  uint64_t (*check)(lean_object *) = dlsym(h, "gw_check");
  lean_object *w = init(n); uint64_t acc = 0;
  for (int f = 0; f < frames; f++) {
    if (!strcmp(mode, "step")) w = step(n, 250, f, w);
    else if (!strcmp(mode, "touch")) { lean_inc(w); acc += touch(w); }
    else w = rt(w);
  }
  lean_inc(w); printf("mode=%s frames=%d checksum=%llu touch=%llu\n", mode, frames, (unsigned long long)check(w), (unsigned long long)acc);
  return 0;
}
