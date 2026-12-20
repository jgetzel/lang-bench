#!/usr/bin/env python3
import csv, math, sys
"""rerun_table.py DESKTOP.tsv FN.tsv CONTROL.tsv NEW.tsv: before/after of the hpl rows (markdown), then one line per geomean and check.
Before: hpl in DESKTOP.tsv, hpl-fn in FN.tsv; after: NEW.tsv; other languages from DESKTOP.tsv; wall before from CONTROL.tsv (same machine as NEW)."""

rd = lambda f: {(r["program"], r["build"] if r["language"] in ("hpl","lean") else r["language"]+" "+r["build"]): r for r in csv.DictReader(open(f), delimiter="\t") if r["language"]}
desk, fn, old, new = map(rd, sys.argv[1:5])
f = lambda r, c: float(r[c])
e9 = lambda x: f"{x/1e9:.2f}e9"
progs = sorted({p for p, b in new})
print("| program | build | instructions before | after | after/before | x C -O2 before | after | allocations before | after | peak MB before | after | wall ms before (ryzen-ai-9-hx-370, old hpl) | after (ryzen-ai-9-hx-370) |\n|" + "---|"*13)
for p in progs:
    for b in ("hpl", "hpl-fn", "hpl-hand"):
        if (p, b) not in new: continue
        n = new[p, b]; o = fn[p, b] if b == "hpl-fn" else desk[p, b]; c = f(desk[p, "c O2"], "instructions_u"); w = old[p, b]
        print(f"| {p} | {b} | {e9(f(o,'instructions_u'))} | {e9(f(n,'instructions_u'))} | {f(n,'instructions_u')/f(o,'instructions_u'):.2f} | {f(o,'instructions_u')/c:.2f} | {f(n,'instructions_u')/c:.2f} | {int(f(o,'allocs')):,} | {int(f(n,'allocs')):,} | {f(o,'peak_rss_kb')/1024:.1f} | {f(n,'peak_rss_kb')/1024:.1f} | {f(w,'wall_ms'):.0f} | {f(n,'wall_ms'):.0f} |")
gm = lambda xs: math.exp(sum(map(math.log, xs))/len(xs))
groups = {p: desk[p, "hpl"]["group"] for p in progs}
for col in ("instructions_u", "peak_rss_kb"):
    for other in ("lean", "c O2", "rust release", "go go", "haskell O2"):
        for g in ("all", "kernel", "functional", "ordinary", "game"):
            ps = [p for p in progs if g in ("all", groups[p])]
            print(f"geomean {col} {other} / hpl, {g} (n={len(ps)}): before {gm([f(desk[p,other],col)/f(desk[p,'hpl'],col) for p in ps]):.2f} after {gm([f(desk[p,other],col)/f(new[p,'hpl'],col) for p in ps]):.2f}")
print("control: old hpl on the ryzen-ai-9-hx-370 / on the ryzen-5-5600x, instructions:", " ".join(f"{p} {f(old[p,'hpl'],'instructions_u')/f(desk[p,'hpl'],'instructions_u'):.4f}" for p in progs))
print("fn / imperative after:", " ".join(f"{p} {f(new[p,'hpl-fn'],'instructions_u')/f(new[p,'hpl'],'instructions_u'):.2f}" for p in progs if (p,'hpl-fn') in new))
print("hpl-fn / lean-fn after:", " ".join(f"{p} {f(new[p,'hpl-fn'],'instructions_u')/f(fn[p,'lean-fn'],'instructions_u'):.2f}" for p in progs if (p,'hpl-fn') in new and (p,'lean-fn') in fn))
print("hpl after / lean:", " ".join(f"{p} {f(new[p,'hpl'],'instructions_u')/f(desk[p,'lean'],'instructions_u'):.2f}" for p in progs))
