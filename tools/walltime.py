import sys, os, subprocess, hashlib, time, resource, statistics, datetime, tempfile, threading

W, runs, out = sys.argv[1], int(sys.argv[2]), sys.argv[3]
HEAD = "date program group language build args ok wall_ms wall_min_ms cpu_ms instructions_u peak_rss_kb bin_bytes startup_ms allocs alloc_bytes sloc cycles_u ipc l1d_miss l2_miss mem_fills branch_miss l1d_mpki l2_mpki mem_mpki branch_mpki hw_pct load note build_ms build_cpu_ms build_rss_kb rebuild_ms build_stages sys_ms minor_faults major_faults bin_bytes_stripped".split()
today = datetime.date.today().isoformat()
fails = []


def spec(p):
    r = subprocess.run(["bash", "-c", 'cd "$1"; group=; args=; stack_kb=; sha256=; . ./spec; printf "%s\\0%s\\0%s\\0%s" "$group" "$args" "${stack_kb:-8192}" "$sha256"', "x", p], capture_output=True, check=True)
    return r.stdout.decode().split("\0")


def runnable():
    return int(open("/proc/loadavg").read().split()[3].split("/")[0]) - 1


def one(binp, p, args, stack_kb):
    soft = stack_kb * 1024

    def pre():
        hard = resource.getrlimit(resource.RLIMIT_STACK)[1]
        resource.setrlimit(resource.RLIMIT_STACK, (soft if hard == resource.RLIM_INFINITY else min(soft, hard), hard))
    fd, tmp = tempfile.mkstemp(dir="/dev/shm")
    before = resource.getrusage(resource.RUSAGE_CHILDREN)
    t0 = time.perf_counter_ns()
    pr = subprocess.Popen([binp] + args.split(), cwd=p, stdout=fd, stderr=subprocess.DEVNULL, preexec_fn=pre)
    lock = threading.Lock()
    reaped = []

    def expire():
        with lock:
            if not reaped:
                os.kill(pr.pid, 9)
    timer = threading.Timer(600, expire)
    timer.start()
    _, status, _ = os.wait4(pr.pid, 0)
    t1 = time.perf_counter_ns()
    with lock:
        reaped.append(1)
    timer.cancel()
    pr.returncode = rc = os.waitstatus_to_exitcode(status)
    after = resource.getrusage(resource.RUSAGE_CHILDREN)
    os.close(fd)
    h = hashlib.sha256()
    with open(tmp, "rb") as f:
        while True:
            c = f.read(1 << 22)
            if not c:
                break
            h.update(c)
    os.unlink(tmp)
    cpu = (after.ru_utime - before.ru_utime + after.ru_stime - before.ru_stime) * 1000
    return rc, h.hexdigest(), (t1 - t0) / 1e6, cpu


rows = [l.split() for l in open(os.path.join(W, "rows"))]
progs = []
for p, b, src in rows:
    if p not in progs:
        progs.append(p)
with open(out, "w") as o:
    o.write("\t".join(HEAD) + "\n")

    def rec(p, group, lang, build, args, ok, wall, wmin, cpu, size, load, note):
        v = dict.fromkeys(HEAD, "NA")
        v.update(date=today, program=p, group=group, language=lang, build=build, args=args, ok=ok, wall_ms=wall, wall_min_ms=wmin, cpu_ms=cpu, bin_bytes=size, load=load, note=note)
        o.write("\t".join(str(v[k]) for k in HEAD) + "\n")
        o.flush()

    for p in progs:
        group, args, stack_kb, sha = spec(p)
        stack_kb = int(stack_kb)
        builds = [("rust", "release", os.path.join(W, p, "rust"))]
        for pp, b, src in rows:
            if pp == p:
                for m in ("plain", "typed"):
                    builds.append(("hpl", b if m == "plain" else b + "-typed", os.path.join(W, p, b + "-" + m, "main")))
        live = []
        for lang, name, binp in builds:
            if not os.path.exists(binp):
                rec(p, group, lang, name, args, "FAIL", "NA", "NA", "NA", "NA", "NA", "build failed")
                fails.append((p, name, "build failed"))
                continue
            rc, got, ms, cpu = one(binp, p, args, stack_kb)
            if rc != 0 or got != sha:
                note = "exit %s, output sha256 %s is not the spec's %s" % (rc, got, sha)
                rec(p, group, lang, name, args, "FAIL", "NA", "NA", "NA", os.path.getsize(binp), "NA", note)
                fails.append((p, name, note))
                continue
            live.append([lang, name, binp, [], []])
        loads = []
        for r in range(runs):
            k = r % len(live) if live else 0
            for ent in live[k:] + live[:k]:
                if ent[3] is None:
                    continue
                loads.append(runnable())
                rc, got, ms, cpu = one(ent[2], p, args, stack_kb)
                if rc != 0 or got != sha:
                    fails.append((p, ent[1], "run %d: exit %s sha %s" % (r, rc, got)))
                    ent[3] = None
                    continue
                ent[3].append(ms)
                ent[4].append(cpu)
        load = "%.2f" % (sum(loads) / len(loads)) if loads else "NA"
        for lang, name, binp, ws, cs in live:
            if not ws:
                rec(p, group, lang, name, args, "FAIL", "NA", "NA", "NA", os.path.getsize(binp), load, "a timed run failed")
                continue
            rec(p, group, lang, name, args, "ok", "%.2f" % statistics.median(ws), "%.2f" % min(ws), "%.2f" % statistics.median(cs), os.path.getsize(binp), load, "runs=%d interleaved" % len(ws))
        print("done", p, flush=True)
for f in fails:
    print("FAIL", *f, flush=True)
sys.exit(1 if fails else 0)
