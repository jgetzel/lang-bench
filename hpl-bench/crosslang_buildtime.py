#!/usr/bin/env python3
import os, resource, shutil, subprocess, sys, tempfile, time

N = int(os.environ.get("N", "3"))
LB = os.environ.get("LB", os.path.expanduser("~/workspace/lang-bench"))
HPL = os.environ["HPL"]
LEANER_LEAN_PATH = os.environ["LEANER_LEAN_PATH"]
WAIT = float(os.environ.get("LB_WAIT_LOAD", "1.3"))
os.environ.setdefault("ELAN_TOOLCHAIN", open(LB + "/lean-toolchain").read().strip())
SCR = tempfile.mkdtemp(prefix="xlbt.")
CONSTS = {
    "c": ("c/main.c", "\nstatic const int lbRebuild = %d;\n"),
    "rust": ("rust/main.rs", "\n#[allow(dead_code)]\nconst LB_REBUILD: i32 = %d;\n"),
    "go": ("go/main.go", "\nconst lbRebuild = %d\n"),
    "haskell": ("haskell/Main.hs", "\nlbRebuild :: Int\nlbRebuild = %d\n"),
    "lean": ("lean/Main.lean", "\ndef lbRebuild : Nat := %d\n"),
}
os.environ["LEAN_CC"] = LB + "/tools/clang-cc"


def load1():
    return float(open("/proc/loadavg").read().split()[0])


def wait_quiet():
    t0 = time.time()
    while load1() >= WAIT:
        if time.time() - t0 > 7200:
            sys.exit("crosslang_buildtime: load stayed >= %s for 2 h; retry later" % WAIT)
        time.sleep(20)


def run_stage(cmd, cwd):
    r0 = resource.getrusage(resource.RUSAGE_CHILDREN)
    t0 = time.monotonic()
    p = subprocess.run(["bash", "-c", cmd], cwd=cwd, capture_output=True, text=True)
    wall = (time.monotonic() - t0) * 1000
    r1 = resource.getrusage(resource.RUSAGE_CHILDREN)
    if p.returncode != 0:
        sys.exit("crosslang_buildtime: failed (%d) in %s: %s\n%s" % (p.returncode, cwd, cmd, (p.stdout + p.stderr)[-1500:]))
    return wall, ((r1.ru_utime - r0.ru_utime) + (r1.ru_stime - r0.ru_stime)) * 1000, p.stderr


def stages(cfg, D):
    lp = "LEAN_PATH=%s" % LEANER_LEAN_PATH
    if cfg == "c-O2":
        return [("cc", "clang -O2 src/main.c -o out -lm")]
    if cfg == "rust-release":
        return [("rustc", "rustc --edition 2021 -C opt-level=3 src/main.rs -o out")]
    if cfg == "rust-debug":
        return [("rustc", "rustc --edition 2021 -C opt-level=0 -C debuginfo=2 -C incremental=%s/inc src/main.rs -o out" % D)]
    if cfg == "go":
        return [("go", "cd src && GO111MODULE=off GOCACHE=$GOCACHE go build -o ../out main.go")]
    if cfg == "haskell-O2":
        return [("ghc", "ghc -O2 -rtsopts -outputdir hs.o -o out src/Main.hs")]
    if cfg == "lean":
        return [("lean", "cd src && %s lean -c ../x.c Main.lean" % lp),
                ("cc", "leanc -O3 -DNDEBUG -c x.c -o x.o"),
                ("link", "leanc x.o stub.o -o out")]
    if cfg in ("hpl-release", "hpl-dev"):
        opt, prof = ("-O3 -DNDEBUG", "") if cfg == "hpl-release" else ("-O0 -g", " --debug")
        return [("hpl", "%s %s src/Main.lean -o x.c%s -Z timings 2> x.timings" % (lp, HPL, prof)),
                ("cc", "leanc %s -c x.c -o x.o" % opt),
                ("link", "leanc x.o stub.o -o out")]
    sys.exit("unknown config " + cfg)


def lang_of(cfg):
    return {"c-O2": "c", "rust-release": "rust", "rust-debug": "rust", "go": "go", "haskell-O2": "haskell", "lean": "lean",
            "hpl-release": "lean", "hpl-dev": "lean"}[cfg]


def prep(prog, cfg, k):
    lang = lang_of(cfg)
    D = tempfile.mkdtemp(prefix="b.", dir=SCR)
    sub, txt = CONSTS[lang]
    shutil.copytree(os.path.join(LB, prog, os.path.dirname(sub)), D + "/src")
    f = os.path.join(D, "src", os.path.basename(sub))
    open(f, "a").write(txt % (1000 + k))
    if lang == "lean":
        subprocess.run(["bash", "-c", "leanc -c %s/tools/annot_stub.c -o stub.o" % LB], cwd=D, check=True, capture_output=True)
    return D, f, txt


def timings(D):
    out = {}
    p = os.path.join(D, "x.timings")
    if os.path.exists(p):
        for l in open(p):
            f = l.rstrip("\n").split("\t")
            if len(f) == 3 and f[0] == "time":
                try: out["hpl." + f[1]] = float(f[2])
                except ValueError: pass
    return out


def one(prog, cfg, situation):
    best = None
    go = cfg == "go"
    gcache = os.path.join(SCR, "gocache-primed")
    for k in range(N):
        wait_quiet()
        ld = load1()
        D, f, txt = prep(prog, cfg, 10 * k + 1)
        env_cache = ""
        if go:
            if situation == "fresh":
                gc = os.path.join(D, "gocache")
            else:
                if not os.path.isdir(gcache):
                    os.makedirs(gcache)
                    subprocess.run(["bash", "-c", "cd %s/%s/go && GO111MODULE=off GOCACHE=%s go build -o /dev/null main.go" % (LB, prog, gcache)], check=True)
                gc = gcache
            os.environ["GOCACHE"] = gc
        if cfg == "rust-debug":
            os.makedirs(D + "/inc", exist_ok=True)
        S = stages(cfg, D)
        if situation == "edit":
            for n, c in S:
                run_stage(c, D)
            txt2 = open(f).read().replace(txt % (1000 + 10 * k + 1), txt % (1000 + 10 * k + 2))
            open(f, "w").write(txt2)
        w = c_ = 0.0
        st = {}
        for n, c in S:
            a, b, _ = run_stage(c, D)
            w += a; c_ += b; st[n] = a
        st.update(timings(D))
        if best is None or w < best[0]:
            best = (w, c_, ld, st, D)
        else:
            shutil.rmtree(D, ignore_errors=True)
    return best


def libcopy(prog, cfg, D):
    import re
    c = open(D + "/x.c").read()
    funcs, lib, cur, n = 0, [0, 0], None, 0
    for l in c.splitlines(keepends=True):
        if cur is None:
            m = re.match(r"^(?:LEAN_EXPORT |static |LEAN_NOINLINE )*\S.*?\b(\w+)\(.*\)\s*\{\s*$", l)
            if m and not l.startswith(("if", "for", "while", "switch")):
                cur, n = m.group(1), len(l)
        else:
            n += len(l)
            if l.startswith("}"):
                funcs += 1
                if "hpl__lib" in cur:
                    lib[0] += 1; lib[1] += n
                cur = None
    return "c_bytes=%d\tfuncs=%d\tlib_funcs=%d\tlib_func_bytes=%d" % (len(c), funcs, lib[0], lib[1])


def main():
    args = sys.argv[1:]
    progs, cfgs, sits = [], [], []
    cur = progs
    for a in args:
        if a == "--config": cur = cfgs
        elif a == "--situation": cur = sits
        else: cur.append(a)
    allp = sorted(d for d in os.listdir(LB) if os.path.exists(os.path.join(LB, d, "spec")))
    progs = progs or allp
    cfgs = cfgs or ["c-O2", "rust-release", "rust-debug", "go", "haskell-O2", "lean", "hpl-release", "hpl-dev"]
    sits = sits or ["clean", "edit", "fresh"]
    for prog in progs:
        for cfg in cfgs:
            for sit in sits:
                if sit == "fresh" and cfg not in ("go", "rust-debug"):
                    continue
                w, c, ld, st, D = one(prog, cfg, sit)
                print("build\t%s\t%s\t%s\t%d\t%d\t%.2f\t%s" % (prog, cfg, sit, w, c, ld, ";".join("%s=%d" % (k, v) for k, v in st.items())), flush=True)
                if sit == "clean" and cfg.startswith("hpl"):
                    print("lib\t%s\t%s\t%s" % (prog, cfg, libcopy(prog, cfg, D)), flush=True)
                shutil.rmtree(D, ignore_errors=True)
    shutil.rmtree(SCR, ignore_errors=True)


main()
