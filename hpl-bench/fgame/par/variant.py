#!/usr/bin/env python3
import sys
src, out = sys.argv[1], sys.argv[2]
s = open(src).read()
def sub(old, new):
    global s
    assert s.count(old) == 1, old
    s = s.replace(old, new)
if len(sys.argv) > 3:
    sub('def NP : Nat := 256\n', f'def NP : Nat := {int(sys.argv[3])}\n')
if len(sys.argv) > 4 and sys.argv[4] == 'live':
    sub('  parts : Array Ent := Array.replicate NP ent0\n', '  parts : Array Ent := Array.replicate NP { ent0 with kind := 6, t := 1.0e9, vx := 10.0 }\n')
sub('module\npublic import Leaner.Annot\npublic import Leaner.Annot.CLayout\n', 'import Leaner.Annot\nimport Leaner.Annot.CLayout\nimport LeanerPar\n')
sub('\npublic section\n', '\nsection\n')
sub('def systems : List (World → World) := [particles, stress, warm, stats, render]\n', '''\
@[noinline] def partsSys (ps : Array Ent) : Array Ent :=
  ps.map fun e =>
    if e.kind == 0 then e else
    let t := e.t - DT
    if t <= 0.0 then { e with kind := 0 }
    else { e with x := e.x + e.vx * DT, y := e.y + e.vy * DT, vy := e.vy + 500.0 * DT, t := t }

@[noinline] def ballsSys (tiles : @& Array Ent) (bs : Array Ent) (rng : UInt32) : Array Ent × UInt32 :=
  (bs.mapM (m := StateM UInt32) fun e => do
    let r ← roll
    return if e.kind == 8 then ball tiles e r else spawnBall r).run rng

def physics (w : World) : World :=
  let (ps, (bs, rng)) := LeanerPar.join partsSys (fun (bs, r) => ballsSys w.tiles bs r) w.parts (w.balls, w.s.rng)
  { w with parts := ps, balls := bs, s := { w.s with rng := rng } }

def systems : List (World → World) := [physics, warm, stats, render]
''')
open(out, 'w').write(s)
