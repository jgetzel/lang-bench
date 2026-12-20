#!/usr/bin/env python3
import json, re, sys, os, glob, collections
LIB = re.compile(r'(CommJson|Batteries|Parser)\b'); DRV = re.compile(r'(Json|Bat|Parser)Driver$')
def defs(d):
    m = {}
    for f in glob.glob(f'{d}/**/*.c', recursive=True):
        mod = os.path.relpath(f, d)[:-2].replace('/', '.')
        if mod.endswith(('.part1', '.part2')): continue
        for s in re.findall(r'^[\w \*]*?\b([A-Za-z_]\w*)\s*\([^;{]*\)\s*\{', open(f, errors='replace').read(), re.M): m[s] = mod
    return m
LIBC = re.compile(r'libc\.|libm\.|ld-linux|libgcc|libdl|libpthread|vgpreload')
ALLOC = {'lean_alloc_small_object_core', 'mi_malloc', 'malloc', 'calloc', 'realloc'}
def parse(path, allocs=None):
    names, objs, cost, cur_ob, cur_fn, skip, fnob, calls, cfn = {}, {}, collections.Counter(), None, None, False, {}, collections.Counter(), None
    for l in open(path):
        m = re.match(r'(ob|fn|cfn|cob)=\((\d+)\)(?: (.*))?$', l)
        if m:
            k, i, nm = m.groups(); t = objs if k in ('ob', 'cob') else names
            if nm is not None: t[i] = nm.strip()
            if k == 'ob': cur_ob = i
            elif k == 'fn': cur_fn = i; fnob[i] = cur_ob
            elif k == 'cfn': cfn = i
            continue
        if l.startswith('calls='): skip = True; calls[cfn] += int(l[6:].split()[0]); continue
        if l[:1].isdigit() or l[:1] in '+-*':
            if skip: skip = False; continue
            p = l.split()
            if len(p) >= 2 and cur_fn is not None: cost[cur_fn] += int(p[1])
    res = {}
    for i, v in cost.items():
        k = (re.sub(r"'\d+$", '', names.get(i, '?')), objs.get(fnob.get(i), '?')); res[k] = res.get(k, 0) + v
    if allocs is not None: allocs.append(sum(v for i, v in calls.items() if names.get(i) in ALLOC))
    return res
def owner(sym, ob, be):
    if LIBC.search(ob): return 'libc'
    if be == 'rust': return 'rust'
    mod = D[be].get(sym)
    if mod: return 'driver' if DRV.match(mod) else 'lib' if LIB.match(mod) else 'driver'
    if re.match(r'(l_|_init_l_|initialize_)', sym): return 'lean_core'
    if re.match(r'(mi_|_mi_|lean_alloc|lean_free|lean_dec_ref|lean_inc_ref|lean::lean_del|lean_del|lean_dealloc|operator (new|delete)|malloc|free)', sym): return 'rt_mem'
    if re.match(r'(__gmp|mpn_|mpz_|lean_int_big|lean_nat_big|lean_big|lean_int64_to_int_sint|lean_cstr_to_nat|lean_nat_.*big)', sym) or 'big' in sym: return 'rt_big'
    return 'rt_fn'
if __name__ == '__main__':
  out = sys.argv[1]; as_json = '--json' in sys.argv
  D = {'lean': defs(f'{out}/c-lean'), 'hpl': defs(f'{out}/c-hpl')}
  rows = []; cols = ['lib', 'driver', 'lean_core', 'rt_mem', 'rt_big', 'rt_fn', 'libc', 'rust']
  for cg in sorted(glob.glob(f'{out}/*.cg')):
      prog, be = os.path.basename(cg)[:-3].split('.')
      tot = collections.Counter(); syms = []
      na = []
      for (sym, ob), v in parse(cg, na).items():
          o = owner(sym, ob, be); tot[o] += v; syms.append((v, o, sym))
      total = sum(tot.values())
      rows.append(dict(rec='owner', prog=prog, backend=be, total=total, **{c: tot[c] for c in cols}))
      rows.append(dict(rec='allocs', prog=prog, backend=be, calls=na[0]))
      for r, (v, o, s) in enumerate(sorted(syms, reverse=True)[:12], 1):
          rows.append(dict(rec='top', prog=prog, backend=be, rank=r, owner=o, symbol=s, instructions=v, share=round(v / total, 4)))
  for r in rows:
      if as_json: print(json.dumps(r, sort_keys=True))
      elif r['rec'] == 'allocs': print('\t'.join(['allocs', r['prog'], r['backend'], str(r['calls'])]))
      elif r['rec'] == 'owner': print('\t'.join(['owner', r['prog'], r['backend'], str(r['total'])] + [str(r[c]) for c in cols]))
      else: print('\t'.join(['top', r['prog'], r['backend'], str(r['rank']), r['owner'], r['symbol'], str(r['instructions']), str(r['share'])]))
