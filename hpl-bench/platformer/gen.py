#!/usr/bin/env python3
import re, sys
src, out = sys.argv[1], sys.argv[2]
old = len(sys.argv) > 3 and sys.argv[3] == 'old'
L = open(src).read().split('\n')
def ix(pat, frm=0):
    for i in range(frm, len(L)):
        if re.match(pat, L[i]): return i
    raise SystemExit('gen.py: no line ' + pat)
host, now, st0, hsh = ix(r'-- ==== host ===='), ix(r'def now '), ix(r'def st0'), ix(r'def hsh ')
res, run, fnv, cs = ix(r'def resize'), ix(r'/-- `k` steps'), ix(r'/-- FNV-1a over'), ix(r'def checksum')
cs_end = ix(r'  return h', cs)
body = L[:host] + [L[now], ''] + L[st0:hsh - 1] + L[res - 1:run - 1] + L[fnv:cs_end + 1]
s = '\n'.join(body)
s = s.replace('\npublic section\n', '\nsection\n')
s = s.replace('module\npublic import Leaner.Annot\npublic import Leaner.Annot.CLayout\nimport Leaner.Annot.NoAlloc\n',
              'import Leaner.Annot\nimport Leaner.Annot.CLayout\nimport Leaner.Annot.NoAlloc\n' + ('' if old else 'import LeanerPar\n'))
bufs = '' if old else '  let mut ps := Array.replicate NP ent0\n'
call = "update s i es" + ('' if old else ' ps')
tup = "(s', es')" if old else "(s', es', ps')"
upd = "    es := es'\n" + ('' if old else "    ps := ps'\n")
s += f'''

def main (args : List String) : IO UInt32 := do
  let k := args[0]!.toNat!
  let n := args[1]!.toNat!
  let mut es := resize #[] k
{bufs}  let mut s := st0
  let mut climb := false
  let mut sum : UInt64 := 0
  let _ ← now
  for f in [0:n] do
    let (i, c) := bot s es climb
    climb := c
    let t0 ← now
    let {tup} := {call}
    s := s'
{upd}    let t := (← now) - t0
    if f >= n / 10 then sum := sum + t
  IO.println s!"bench step_ns_avg {{sum / (n - n / 10).toUInt64}}\\nbench checksum {{checksum es{'' if old else ' ps'}}}"
  return 0
end
'''
open(out, 'w').write(s)
