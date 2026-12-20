#!/usr/bin/env python3
import csv, json, math, os, re, statistics, sys

LANGS = [
    ("hpl", "hpl", {"*": "hpl"}, {"*": "hpl"}),
    ("lean", "Lean", {"*": "lean"}, {"*": "Lean's own backend"}),
    ("c", "C", {"*": "O3"}, {"*": "clang -O3"}),
    ("rust", "Rust", {"*": "release"}, {"*": "opt-level 3"}),
    ("go", "Go", {"*": "go"}, {"*": "go build"}),
    ("cs", "C#", {"wall": "jit-warm", "instr": "jit", "rss": "jit", "bin": "aot"},
     {"wall": "JIT, warm", "instr": "JIT, cold", "rss": "JIT, cold", "bin": "NativeAOT"}),
    ("haskell", "Haskell", {"*": "O2"}, {"*": "GHC -O2"}),
]
BASE = "c"
REAL_BASE = "rust"
MEASURES = [
    ("wall", "wall_ms", "Wall time", "ms"),
    ("instr", "instructions_u", "Instructions", "count"),
    ("rss", "peak_rss_kb", "Peak memory", "kb"),
    ("bin", "bin_bytes_stripped", "Binary size", "bytes"),
]
GROUPS = [
    ("kernel", "Kernels", "Benchmarks Game programs, the plain entries"),
    ("functional", "Functional", "Koka's benchmark set, the 2019 Lean 4 benchmarks"),
    ("ordinary", "Ordinary", "Tasks from kostya/benchmarks"),
    ("game", "Game", "An entity simulation written in natural Lean"),
    ("game2", "Game features", "The game plus one feature each; -fn rows are a functional Lean variant, the same C and Rust"),
    ("shape", "Fixed shapes", "Fixed-length arrays: Vector and Array (Array Float)"),
    ("real", "Larger programs", "Records, closures, hash maps and graphs"),
]
CORE = ["kernel", "functional", "ordinary", "game"]
DESC = {
    "nbody": "Five-body orbit simulation",
    "spectralnorm": "Spectral norm by power iteration",
    "mandelbrot": "Mandelbrot set bitmap",
    "fannkuchredux": "Pancake flips over every permutation",
    "binarytrees": "Allocate and walk binary trees",
    "rbtree": "Red-black tree inserts, then a fold",
    "deriv": "Repeated symbolic derivatives of x^x",
    "nqueens": "All N-queens solutions as shared lists",
    "cfold": "Reassociate and fold a deep expression",
    "json": "Hand-written JSON parser",
    "bf": "Brainfuck interpreter on bench.b",
    "game": "K balls, N steps on a tile map",
    "game2-base": "The game through a World and system list",
    "game2-churn": "Entities die and spawn every step",
    "game2-dispatch": "Bots with closure behaviours",
    "game2-hashmap": "Id to entity hash map lookups",
    "game2-interp": "Keeps the last step, hashes midpoints",
    "game2-pairs": "Close pairs on a grid every step",
    "game2-simd": "Float32 particle loop",
    "game2-trees": "Quadtree rebuilt every step",
    "vec3": "Particles on Vector Float 3",
    "board": "Tic-tac-toe minimax on Vector Cell 9",
    "mat4": "4x4 matrix chain on Array (Array Float)",
    "real-json": "JSON parse and print",
    "real-regex": "Regular expression matcher",
    "real-interp": "Tree-walking interpreter",
    "real-dijkstra": "Shortest paths on a graph",
    "real-bytecodevm": "Bytecode virtual machine",
    "real-csv": "CSV parse and report",
    "real-ray": "Ray tracer",
    "real-kruskal": "Minimum spanning tree",
}
FAIRNESS = [
    "The same algorithm, data structures and input in every language, on one thread of program code.",
    "Every run's output is checked against the expected sha256 before anything is measured.",
    "Idiomatic safe code a competent user would write: no unsafe, no hand-written SIMD, no tuned Benchmarks Game entries. Bounds checks stay on.",
    "Each language manages memory its own way: Go, C# and Haskell collect garbage, Lean and hpl count references and reuse unique cells, C and Rust own their data.",
    "Wall time is the median of the runs. C# wall time is taken warm: the median of runs 3 to 5 of Main inside one process.",
    "Deep recursion (cfold) runs under the same stack limit in every language.",
]


def num(s):
    try:
        v = float(s)
    except (TypeError, ValueError):
        return None
    return v if math.isfinite(v) else None


def clean(s):
    s = re.sub(r"(https?://\S+|file:\S+|~/\S+|/(home|tmp|nix|run|etc|var|usr)/\S*)", "", s or "")
    s = re.sub(r"\s*\([^()]*(#\d+|research/\d+)[^()]*\)", "", s)
    return re.sub(r"\s{2,}", " ", s).strip()


def gm(xs):
    xs = [x for x in xs if x and x > 0]
    return math.exp(sum(map(math.log, xs)) / len(xs)) if xs else None


def read_meta(tsv):
    meta = {}
    path = re.sub(r"\.tsv$", ".meta.tsv", tsv)
    if os.path.exists(path):
        for line in open(path):
            k, _, v = line.rstrip("\n").partition("\t")
            meta[k] = v
    return meta


def run_list(tsvs, metas, rows, notes):
    out = []
    for i, m in enumerate(metas):
        used = [r for r in rows if r["_run"] == i and r["ok"] == "ok"]
        lds = sorted(x for x in (num(r["load"]) for r in used) if x is not None)
        s = re.search(r"\b([0-9a-f]{40})\b", m.get("version_hpl", ""))
        out.append({
            "date": m.get("date", ""), "runs": m.get("runs", ""), "cpu": m.get("cpu", ""),
            "quiet": m.get("quiet_at_start", "").split(":")[0].strip(),
            "hpl": s.group(1)[:9] if s else "",
            "rows": len(used),
            "programs": list(dict.fromkeys(r["program"] for r in used)),
            "langs": list(dict.fromkeys(r["language"] for r in used)),
            "load_med": statistics.median(lds) if lds else None,
            "load_max": lds[-1] if lds else None,
            "load_over15": sum(1 for x in lds if x >= 1.5),
            "load_over2": sum(1 for x in lds if x >= 2),
            "load_rows": len(lds),
            "note": notes.get(i, ""),
        })
    return out


def main():
    argv, tsvs, load_note, run_notes = sys.argv[1:], [], "", []
    while argv:
        a = argv.pop(0)
        if a == "--load-note":
            load_note = argv.pop(0)
        elif a == "--run-note":
            run_notes.append((argv.pop(0), argv.pop(0)))
        else:
            tsvs.append(a)
    if not tsvs:
        sys.exit("usage: page.py [--load-note TEXT] [--run-note RESULTS.tsv TEXT]... RESULTS.tsv [LATER.tsv ...] > page.html")
    same = lambda a, b: os.path.realpath(a) == os.path.realpath(b) or os.path.basename(a) == os.path.basename(b)
    notes = {i: " ".join(([load_note] if i == 0 and load_note else []) + [t for p, t in run_notes if same(p, tsv)]) for i, tsv in enumerate(tsvs)}
    template = os.path.join(os.path.dirname(os.path.abspath(__file__)), "page.html")
    metas = [read_meta(t) for t in tsvs]
    meta = metas[0]
    by, order, hist = {}, [], {}
    for i, tsv in enumerate(tsvs):
        for r in csv.DictReader(open(tsv), delimiter="\t"):
            k = (r["program"], r["language"], r["build"])
            r["_run"] = i
            hist.setdefault(k, []).append(r)
            if k in by:
                r["_prev"] = by[k]
            else:
                order.append(k)
            by[k] = r
    ok_run = {}
    for k in order:
        if by[k]["ok"] == "ok":
            ok_run[k[:2]] = max(ok_run.get(k[:2], -1), by[k]["_run"])
    order = [k for k in order if by[k]["ok"] == "ok" or ok_run.get(k[:2], -1) <= by[k]["_run"]]
    by = {k: by[k] for k in order}
    rows = [by[k] for k in order]

    langs = []
    seen = {r["language"] for r in rows}
    for key, name, builds, sub in LANGS:
        if key in seen:
            langs.append({"key": key, "name": name, "builds": builds, "sub": sub})
    for key in dict.fromkeys(r["language"] for r in rows):
        if any(l["key"] == key for l in langs):
            continue
        counts = {}
        for r in rows:
            if r["language"] == key:
                counts[r["build"]] = counts.get(r["build"], 0) + (2 if r["ok"] == "ok" else 1)
        b = max(counts, key=counts.get)
        langs.append({"key": key, "name": key[:1].upper() + key[1:], "builds": {"*": b}, "sub": {"*": b if b != key else ""}})

    def build(l, m):
        return l["builds"].get(m, l["builds"].get("*"))

    def sub(l, m):
        return l["sub"].get(m, l["sub"].get("*", ""))

    progs = list(dict.fromkeys(r["program"] for r in rows))
    group_of = {r["program"]: r["group"] for r in rows}
    args_of = {r["program"]: r["args"] for r in rows}
    gkeys = [g[0] for g in GROUPS] + [g for g in dict.fromkeys(group_of.values()) if g not in [x[0] for x in GROUPS]]
    ginfo = {g[0]: g for g in GROUPS}

    def lookup(p, lang, b):
        r = by.get((p, lang, b))
        if r is None:
            alts = [x for x in rows if x["program"] == p and x["language"] == lang and x["ok"] in ("GAP", "FAIL")]
            r = alts[0] if alts else None
        return r

    def cell(p, l, m, col):
        r = lookup(p, l["key"], build(l, m))
        if r is None:
            return {"s": "none"}
        if r["ok"] != "ok":
            return {"s": r["ok"], "note": clean(r["note"])}
        v = num(r[col])
        if v is None or v <= 0:
            return {"s": "na"}
        out = {"s": "ok", "v": v, "b": r["build"]}
        ld = num(r["load"])
        if ld is not None:
            out["load"] = ld
        if r["_run"]:
            out["run"] = r["_run"]
            prev = r.get("_prev")
            if prev is not None and prev["ok"] == "ok":
                out["prev"] = {"v": num(prev[col]), "load": num(prev["load"]), "run": prev["_run"]}
        return out

    cells, geo = {}, {}
    lk = [l["key"] for l in langs]
    for m, col, _, _ in MEASURES:
        cm = cells[m] = {}
        for p in progs:
            row = {}
            for l in langs:
                row[l["key"]] = cell(p, l, m, col)
            base = row.get(BASE, {})
            if base.get("s") == "ok":
                for k, c in row.items():
                    if c.get("s") == "ok":
                        c["r"] = c["v"] / base["v"]
            cm[p] = row
        gmm = geo[m] = {}
        for g in gkeys + ["core"]:
            members = [p for p in progs if (group_of[p] in CORE if g == "core" else group_of[p] == g)]
            if not members:
                continue
            gg = gmm[g] = {}
            for k in lk:
                rs = [cm[p][k]["r"] for p in members if "r" in cm[p][k]]
                same = [cm[p]["hpl"]["r"] for p in members if "r" in cm[p][k] and "r" in cm[p].get("hpl", {})]
                if rs:
                    gg[k] = {"g": gm(rs), "n": len(rs), "N": len(members), "hpl": gm(same)}

    variants = {}
    for p in progs:
        for l in langs:
            main_b = {build(l, m) for m, *_ in MEASURES}
            vs = []
            for r in rows:
                if r["program"] == p and r["language"] == l["key"] and r["ok"] == "ok" and r["build"] not in main_b and l["key"] in ("hpl", "lean"):
                    v = num(r["wall_ms"])
                    base = cells["wall"][p].get(BASE, {})
                    vs.append({"b": r["build"], "v": v, "r": (v / base["v"]) if v and base.get("s") == "ok" else None, "run": r["_run"]})
            if vs:
                variants.setdefault(p, {})[l["key"]] = vs

    real = {}
    for p in progs:
        rb = cells["wall"][p].get(REAL_BASE, {})
        if rb.get("s") != "ok":
            continue
        real[p] = {k: c["v"] / rb["v"] for k, c in cells["wall"][p].items() if c.get("s") == "ok"}
    real_geo = {}
    real_members = [p for p in progs if group_of[p] == "real"]
    for k in lk:
        rs = [real[p][k] for p in real_members if p in real and k in real[p]]
        if rs:
            real_geo[k] = {"g": gm(rs), "n": len(rs), "N": len(real_members)}

    both = [(cells["wall"][p]["lean"]["v"], cells["wall"][p]["hpl"]["v"]) for p in progs
            if cells["wall"][p].get("lean", {}).get("s") == "ok" and cells["wall"][p].get("hpl", {}).get("s") == "ok"]
    vs_lean = {"g": gm([a / b for a, b in both]), "n": len(both)}

    behind = []
    for p in progs:
        c = cells["wall"][p].get("hpl", {})
        if "r" in c:
            behind.append({"p": p, "r": c["r"], "vs": BASE})
        elif c.get("s") == "ok" and p in real and "hpl" in real[p]:
            behind.append({"p": p, "r": real[p]["hpl"], "vs": REAL_BASE})
    behind.sort(key=lambda x: -x["r"])

    counts = {}
    for r in rows:
        counts[r["ok"]] = counts.get(r["ok"], 0) + 1
    loads = sorted(x for x in (num(r["load"]) for r in rows if r["ok"] == "ok") if x is not None)
    sha = re.search(r"\b([0-9a-f]{40})\b", meta.get("version_hpl", ""))
    first = lambda s: (s or "").split()[0] if s else ""
    ver = lambda k, rx: (re.search(rx, meta.get(k, "")) or [None, ""])[1]
    m_load_first = num(first(meta.get("load_first_row")))
    info = {
        "date": meta.get("date", rows[0]["date"] if rows else ""),
        "hpl": sha.group(1)[:9] if sha else "",
        "cpu": re.sub(r"\s+Processor$", "", meta.get("cpu", "")).strip(),
        "runs": meta.get("runs", ""),
        "pinned": meta.get("pinned", ""),
        "mem_limit": meta.get("mem_limit", ""),
        "load_first": m_load_first,
        "load_med": statistics.median(loads) if loads else None,
        "load_max": loads[-1] if loads else None,
        "load_over2": sum(1 for x in loads if x >= 2),
        "load_rows": len(loads),
        "versions": [
            ["Lean", ver("version_lean", r"version ([0-9][^,\s]*)")],
            ["Lean's clang", ver("version_leanc_clang", r"clang version ([0-9][^\s]*)")],
            ["clang", ver("version_clang", r"clang version ([0-9][^\s]*)")],
            ["rustc", ver("version_rustc", r"rustc ([0-9][^\s]*)")],
            ["Go", ver("version_go", r"go([0-9][^\s]*)")],
            [".NET", ver("version_dotnet", r"([0-9][0-9.]*)")],
            ["GHC", ver("version_ghc", r"([0-9][0-9.]*)")],
        ],
        "flags": [[k[6:], v] for k, v in meta.items() if k.startswith("flags_")],
        "load_over15": sum(1 for x in loads if x >= 1.5),
        "load_note": load_note,
        "lean_version": ver("version_lean", r"version ([0-9][^,\s]*)"),
        "run_list": run_list(tsvs, metas, rows, notes),
        "multi": [{"p": k[0], "l": k[1], "b": k[2], "used": by[k]["_run"],
                   "vals": [{"run": h["_run"], "v": num(h["wall_ms"]), "load": num(h["load"])} for h in hist[k] if h["ok"] == "ok"]}
                  for k in order if sum(1 for h in hist[k] if h["ok"] == "ok") > 1],
        "counts": counts,
        "records": len(rows),
    }
    for k, v in meta.items():
        if k.startswith("version_") and k[8:] not in ("lean", "leanc_clang", "clang", "rustc", "go", "dotnet", "ghc", "hpl", "perf"):
            info["versions"].append([k[8:], first(re.sub(r"^\D*", "", v))])
    info["versions"] = [v for v in info["versions"] if v[1]]

    data = {
        "info": info,
        "langs": [{"key": l["key"], "name": l["name"], "build": {m: build(l, m) for m, *_ in MEASURES},
                   "sub": {m: sub(l, m) for m, *_ in MEASURES}} for l in langs],
        "base": BASE, "realBase": REAL_BASE, "core": CORE,
        "measures": [{"key": m, "label": lab, "unit": u} for m, _, lab, u in MEASURES],
        "groups": [{"key": g, "name": ginfo[g][1] if g in ginfo else g, "desc": ginfo[g][2] if g in ginfo else "",
                    "programs": [p for p in progs if group_of[p] == g]} for g in gkeys if any(group_of[p] == g for p in progs)],
        "programs": {p: {"group": group_of[p], "args": args_of[p],
                         "desc": DESC.get(p) or (DESC.get(p[:-3], "") + ", functional Lean" if p.endswith("-fn") and p[:-3] in DESC else "")} for p in progs},
        "cells": cells, "geo": geo, "variants": variants,
        "real": real, "realGeo": real_geo, "vsLean": vs_lean, "behind": behind,
        "fairness": FAIRNESS,
    }
    blob = json.dumps(data, separators=(",", ":"), allow_nan=False).replace("</", "<\\/")
    html = open(template).read()
    if "/*DATA*/null" not in html:
        sys.exit("page.py: the template has no /*DATA*/null placeholder")
    sys.stdout.write(html.replace("/*DATA*/null", blob))


main()
