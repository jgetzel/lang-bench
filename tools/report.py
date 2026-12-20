#!/usr/bin/env python3
"""report.py RESULTS.tsv [COLUMN]: the markdown table of one results file (second output; the TSV records are the first).
One row per program, one column per language/build, the cell is COLUMN (default wall_ms) and, in brackets, its ratio to hpl's
(over 1: slower than hpl). Then the geometric mean of the ratios per group and over all programs. FAIL and GAP cells say so.
COLUMN build_stages (a --build-time results file): the stage split of the hpl and lean builds instead."""
import csv, math, sys
rows = list(csv.DictReader(open(sys.argv[1]), delimiter="\t"))
col = sys.argv[2] if len(sys.argv) > 2 else "wall_ms"
builds, progs, cell = [], [], {}
for r in rows:
    b = r["language"] if r["build"] in (r["language"], "release", "go") else f'{r["language"]} {r["build"]}'
    if r["build"].startswith(("hpl-", "lean-")): b = r["build"]
    if b not in builds: builds.append(b)
    if r["program"] not in progs: progs.append(r["program"])
    cell[r["program"], b] = r
group = {r["program"]: r["group"] for r in rows}
if col == "build_stages":  # the stage split of the hpl and lean builds; then hpl's phases, summed over the programs
    print("| program | build | elaboration | compiler's passes | clang | link | total ms | largest |\n|---|---|---|---|---|---|---|---|")
    tot, phases = {}, {}
    for r in rows:
        if r["language"] not in ("hpl", "lean") or r["ok"] != "ok" or r[col] == "NA": continue
        st = {k: float(v) for k, v in (kv.split("=") for kv in r[col].split(";"))}
        if r["language"] == "hpl":   # leaner -Z timings: frontend is Lean's elaboration, the other lines are hpl's
            el = st["hpl.frontend"]; own = st["hpl"] - el
            for k, v in st.items():
                if k.startswith("hpl.") and k != "hpl.frontend" and r["build"] == "hpl": phases[k[4:]] = phases.get(k[4:], 0) + v
        else:                        # Lean's profiler: LCNF, IR and C emission; cumulative times, taken from the wall time of lean -c
            own = st.get("lean.compile", 0) + st.get("lean.emitc", 0); el = st["lean"] - own
        v = {"elaboration": el, "compiler's passes": own, "clang": st["clang"], "link": st["link"]}
        if r["build"] == r["language"]:   # the sum row: the plain style only
            for k, x in v.items(): tot.setdefault(r["language"], {}).setdefault(k, 0); tot[r["language"]][k] += x
        row = lambda p, b, v: print(f"| {p} | {b} | " + " | ".join(f"{x:.0f} ({100 * x / sum(v.values()):.0f}%)" for x in v.values()) + f" | {sum(v.values()):.0f} | {max(v, key=v.get)} |")
        row(r["program"], r["build"], v)
    for b, v in tot.items(): row("all programs", b, v)
    t = sum(phases.values())
    print("\nhpl's phases, ms summed over the programs (build hpl): " + ", ".join(f"{k} {v:.0f} ({100 * v / t:.0f}%)" for k, v in sorted(phases.items(), key=lambda kv: -kv[1])))
    sys.exit()
def val(p, b):
    r = cell.get((p, b))
    try: return float(r[col]) if r and r["ok"] == "ok" else None
    except ValueError: return None
print(f"| program ({col}) | " + " | ".join(builds) + " |\n|---|" + "---|" * len(builds))
ratios = {}
for p in progs:
    base, out = val(p, "hpl"), []
    for b in builds:
        v, r = val(p, b), cell.get((p, b))
        if v is None: out.append(r["ok"] if r and r["ok"] != "ok" else "-"); continue
        if base and v > 0: ratios.setdefault((group[p], b), []).append(v / base)  # a zero has no place in a geometric mean
        out.append(f"{v:.6g}" + (f" ({v / base:.2f})" if base else ""))
    print(f"| {p} | " + " | ".join(out) + " |")
gm = lambda xs: f"{math.exp(sum(map(math.log, xs)) / len(xs)):.2f} (n={len(xs)})" if xs else "-"
for g in list(dict.fromkeys(group.values())) + ["all"]:
    print(f"| geomean of ratios to hpl, {g} | " + " | ".join(gm([x for (gg, b), xs in ratios.items() if b == bb and g in (gg, "all") for x in xs]) for bb in builds) + " |")
