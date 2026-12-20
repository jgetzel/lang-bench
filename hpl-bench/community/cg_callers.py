#!/usr/bin/env python3
import re, sys
from collections import defaultdict

path, pat = sys.argv[1], re.compile(sys.argv[2])
names, fn, cfn, take = {}, None, None, 0
calls = defaultdict(lambda: [0, 0])

def name(s):
    m = re.match(r'\((\d+)\)(?: (.*))?$', s)
    if not m: return s
    if m.group(2) is not None: names[m.group(1)] = m.group(2)
    return names.get(m.group(1), s)

for line in open(path, errors='replace'):
    line = line.rstrip('\n')
    if line.startswith('fn='): fn = name(line[3:])
    elif line.startswith('cfn='): cfn = name(line[4:])
    elif line.startswith('calls='): take = int(line[6:].split()[0])
    elif take and line[:1] in '0123456789+-*':
        if pat.search(cfn):
            c = calls[(cfn, fn)]; c[0] += take; c[1] += int(line.split()[1])
        take = 0
tot = defaultdict(lambda: [0, 0])
for (callee, caller), (n, ins) in sorted(calls.items(), key=lambda kv: (-kv[1][0], kv[0])):
    print(f'callers\t{callee}\t{caller}\t{n}\t{ins}')
    tot[callee][0] += n; tot[callee][1] += ins
for callee, (n, ins) in sorted(tot.items()):
    print(f'total\t{callee}\t{n}\t{ins}')
