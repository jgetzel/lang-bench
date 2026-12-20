#!/usr/bin/env python3
import json, re, subprocess, sys
args = [a for a in sys.argv[1:] if a != '--json']; as_json = '--json' in sys.argv
if len(args) < 3: sys.exit("usage: bench/cgasm.py CALLGRIND_OUT BINARY PATTERN [DIV] [--json]; record with valgrind --tool=callgrind --dump-instr=yes")
out, binp, pat = args[:3]
div = float(args[3]) if len(args) > 3 else 1.0
match = (lambda f: f == pat[1:-1]) if pat.startswith('<') else (lambda f: pat in f)
names = {}
def nm(kind, s):
    m = re.match(r'\((\d+)\)\s*(.*)', s)
    if not m: return s
    if m.group(2): names[(kind, m.group(1))] = m.group(2)
    return names.get((kind, m.group(1)), s)
ir, calls, fn, cfn, last, pending = {}, {}, None, None, 0, None
for line in open(out):
    line = line.rstrip('\n')
    if line.startswith('fn='): fn = nm('fn', line[3:]); continue
    if line.startswith('cfn='): cfn = nm('fn', line[4:]); continue
    if line.startswith(('cob=', 'cfi=', 'cfl=')): nm(line[1:3], line[4:]); continue
    if line.startswith(('ob=', 'fl=', 'fi=', 'fe=')): nm(line[:2], line[3:]); continue
    if line.startswith('calls='): pending = int(line[6:].split()[0]); continue
    m = re.match(r'^(0x[0-9a-f]+|[+-]\d+|\*)\s+(?:[+-]?\d+|\*)\s+(\d+)', line)
    if not m: continue
    p = m.group(1); a = int(p, 16) if p.startswith('0x') else last + (0 if p == '*' else int(p)); last = a
    hit = fn is not None and match(fn)
    if pending is not None:
        if hit: n, inc = calls.get(cfn, (0, 0)); calls[cfn] = (n + pending, inc + int(m.group(2)))
        pending = None; continue
    if hit: ir[a] = ir.get(a, 0) + int(m.group(2))
if not ir: sys.exit(f"cgasm: no function matching '{pat}' in {out}; check the name with callgrind_annotate {out}")
self_ir = sum(ir.values()); total = self_ir + sum(v[1] for v in calls.values())
dis = subprocess.run(['objdump', '-d', '-C', '--no-show-raw-insn', '-M', 'att', binp], capture_output=True, text=True, check=True).stdout
insns, show = [], False
for l in dis.splitlines():
    if re.match(r'^[0-9a-f]+ <', l): show = (f'<{pat[1:-1]}>' in l) if pat.startswith('<') else (pat in l)
    m = re.match(r'^\s*([0-9a-f]+):\s*(.*)', l)
    if show and m: insns.append((m.group(1), ir.get(int(m.group(1), 16), 0) / div, m.group(2)))
cl = sorted(calls.items(), key=lambda x: (-x[1][1], x[0]))
if as_json:
    print(json.dumps({"pattern": pat, "div": div, "self_per_it": self_ir / div, "total_per_it": total / div,
                      "calls": [{"callee": c, "calls_per_it": n / div, "inclusive_per_it": inc / div} for c, (n, inc) in cl],
                      "insns": [{"addr": a, "per_it": x, "insn": s} for a, x, s in insns]}))
else:
    print(f"cgasm self pattern={pat} div={div:g} ir={self_ir} per_it={self_ir/div:.2f}")
    for c, (n, inc) in cl: print(f"cgasm call callee={c} calls_per_it={n/div:.3f} inclusive_per_it={inc/div:.1f}")
    print(f"cgasm total per_it={total/div:.1f}")
    for a, x, s in insns: print(f"{x:8.3f} {a}: {s}")
