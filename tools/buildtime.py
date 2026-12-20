#!/usr/bin/env python3
"""buildtime.py RAW PROFILE: the five build columns of one record, space-separated, from tools/buildtime.sh's files.
RAW: lines `kind run stage wall_ms cpu_ms rss_kb` (kind: build, rebuild, detail). PROFILE: the output of lean -Dprofiler=true."""
import re, statistics, sys
runs, rss, phases = {}, 0, {}
for line in open(sys.argv[1]):
    f = line.split()
    if len(f) < 6: continue
    kind, run, kb, cpu, wall, stage = f[0], f[1], f[-1], f[-2], f[-3], " ".join(f[2:-3])
    if kind == "detail":
        try: v = float(wall)
        except ValueError: continue
        phases.setdefault(stage, []).append(v)
        continue
    runs.setdefault(kind, {}).setdefault(run, {})[stage] = (float(wall), float(cpu))
    if kind == "build": rss = max(rss, int(kb))
def med(kind, i):  # median over the runs of the sum over the stages
    return f"{statistics.median(sum(v[i] for v in r.values()) for r in runs[kind].values()):.1f}" if kind in runs else "NA"
stages = [f"{s}={statistics.median(r[s][0] for r in runs['build'].values()):.1f}" for s in next(iter(runs["build"].values()))]
prof = {}
for name, v, unit in re.findall(r"^\t(.+) ([0-9.e+-]+)(s|ms|µs|us|ns)$", open(sys.argv[2], errors="replace").read(), re.M):
    key = "compile" if name.startswith("compilation") else {"C code generation": "emitc", "import": "import"}.get(name)
    if key: prof[key] = prof.get(key, 0) + float(v) * {"s": 1e3, "ms": 1, "µs": 1e-3, "us": 1e-3, "ns": 1e-6}[unit]
detail = [f"{k}={statistics.median(v):.0f}" for k, v in phases.items()] + [f"lean.{k}={v:.0f}" for k, v in prof.items()]
print(med("build", 0), med("build", 1), rss, med("rebuild", 0), ";".join(stages + detail))
