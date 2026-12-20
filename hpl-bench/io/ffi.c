#include <stdint.h>
static inline uint64_t mix(uint64_t x) { return (x * 0x9E3779B97F4A7C15ull) >> 29; }
#ifdef PLAIN
uint64_t io_bench_ffi(uint64_t x) { return mix(x); }
#else
#include <lean/lean.h>
LEAN_EXPORT lean_obj_res io_bench_ffi(uint64_t x) { return lean_io_result_mk_ok(lean_box_uint64(mix(x))); }
#endif
