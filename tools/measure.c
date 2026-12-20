// measure RUNS CMD...: runs CMD RUNS times (stdout and stderr discarded) and prints one line
//   wall_ms=<median> wall_min_ms=<min> cpu_ms=<median user+sys> rss_kb=<max peak resident set>
//   sys_ms=<median system time> minflt=<median minor page faults> majflt=<max major page faults>
// A C program, not a script: a child's ru_maxrss starts at its parent's resident set, so the floor of rss_kb is this program's
// own (about 1.5 MB). A run that does not exit 0: says so on stderr and exits 1.
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
static int cmp(const void *a, const void *b) { double x = *(const double *)a, y = *(const double *)b; return (x > y) - (x < y); }
static double median(double *v, int n) { qsort(v, n, sizeof *v, cmp); return n % 2 ? v[n / 2] : (v[n / 2 - 1] + v[n / 2]) / 2; }
int main(int argc, char **argv) {
  if (argc < 3) { fprintf(stderr, "usage: measure RUNS CMD...\n"); return 2; }
  int runs = atoi(argv[1]); long rss = 0, majflt = 0;
  double *wall = malloc(runs * sizeof *wall), *cpu = malloc(runs * sizeof *cpu), *sys = malloc(runs * sizeof *sys), *flt = malloc(runs * sizeof *flt);
  for (int i = 0; i < runs; i++) {
    struct timespec a, b; struct rusage ru; int st;
    clock_gettime(CLOCK_MONOTONIC, &a);
    pid_t pid = fork();
    if (pid == 0) { int fd = open("/dev/null", O_WRONLY); dup2(fd, 1); dup2(fd, 2); execvp(argv[2], argv + 2); _exit(127); }
    wait4(pid, &st, 0, &ru);
    clock_gettime(CLOCK_MONOTONIC, &b);
    if (st != 0) { fprintf(stderr, "measure: %s ended with wait status %d; run it by hand to see why\n", argv[2], st); return 1; }
    wall[i] = (b.tv_sec - a.tv_sec) * 1e3 + (b.tv_nsec - a.tv_nsec) / 1e6;
    cpu[i] = (ru.ru_utime.tv_sec + ru.ru_stime.tv_sec) * 1e3 + (ru.ru_utime.tv_usec + ru.ru_stime.tv_usec) / 1e3;
    if (ru.ru_maxrss > rss) rss = ru.ru_maxrss;
    sys[i] = ru.ru_stime.tv_sec * 1e3 + ru.ru_stime.tv_usec / 1e3; flt[i] = ru.ru_minflt; if (ru.ru_majflt > majflt) majflt = ru.ru_majflt;
  }
  double mn = wall[0]; for (int i = 1; i < runs; i++) if (wall[i] < mn) mn = wall[i];
  printf("wall_ms=%.2f wall_min_ms=%.2f cpu_ms=%.2f rss_kb=%ld sys_ms=%.2f minflt=%.0f majflt=%ld\n", median(wall, runs), mn, median(cpu, runs), rss, median(sys, runs), median(flt, runs), majflt);
  return 0;
}
