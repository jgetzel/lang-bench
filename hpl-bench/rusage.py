#!/usr/bin/env python3
import os, sys
if len(sys.argv) < 3: sys.exit("usage: rusage.py <outfile> cmd args...")
pid = os.fork()
if pid == 0:
    os.execvp(sys.argv[2], sys.argv[2:])
_, st, ru = os.wait4(pid, 0)
with open(sys.argv[1], "w") as f: f.write("%d %d %d\n" % (ru.ru_stime * 1000, ru.ru_maxrss, ru.ru_minflt))
sys.exit(os.waitstatus_to_exitcode(st))
