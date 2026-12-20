#!/usr/bin/env python3
"""measure.py RUNS CMD...: runs CMD RUNS times (stdout and stderr discarded) and prints one line
wall_ms=<median> wall_min_ms=<min> cpu_ms=<median user+sys> rss_kb=<max peak resident set>
CMD is started through build/exec (tools/exec.c), so about 1 MB is the floor of rss_kb.
Non-zero exit of CMD: prints the status to stderr and exits 1."""
import os, statistics, sys, time
runs, cmd = int(sys.argv[1]), [os.path.join(os.path.dirname(__file__), '..', 'build', 'exec')] + sys.argv[2:]
null = os.open(os.devnull, os.O_WRONLY)
wall, cpu, rss = [], [], 0
for _ in range(runs):
    t = time.perf_counter()
    pid = os.fork()
    if pid == 0:
        os.dup2(null, 1); os.dup2(null, 2)
        try: os.execvp(cmd[0], cmd)
        finally: os._exit(127)
    _, st, ru = os.wait4(pid, 0)
    wall.append((time.perf_counter() - t) * 1000)
    if st != 0: sys.exit(f"measure: {' '.join(cmd)} ended with wait status {st}; run it by hand to see why")
    cpu.append((ru.ru_utime + ru.ru_stime) * 1000); rss = max(rss, ru.ru_maxrss)
print(f"wall_ms={statistics.median(wall):.2f} wall_min_ms={min(wall):.2f} cpu_ms={statistics.median(cpu):.2f} rss_kb={rss}")
