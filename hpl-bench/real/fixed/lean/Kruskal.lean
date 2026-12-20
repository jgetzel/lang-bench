structure UF where
  parent : Array USize
  size : Array USize

namespace UF

def create (n : USize) : UF := Id.run do
  let mut p := Array.mkEmpty n.toNat
  let mut i : USize := 0
  while i < n do
    p := p.push i
    i := i + 1
  return ⟨p, Array.replicate n.toNat 1⟩

partial def find (u : UF) (x : USize) : USize × UF :=
  let p := u.parent[x.toNat]!
  if p == x then (x, u)
  else
    let (r, u') := u.find p
    (r, { u' with parent := u'.parent.set! x.toNat r })

def union (u : UF) (a b : USize) : Bool × UF :=
  let (ra, u1) := u.find a
  let (rb, u2) := u1.find b
  if ra == rb then (false, u2)
  else
    let sa := u2.size[ra.toNat]!
    let sb := u2.size[rb.toNat]!
    if sa < sb then
      (true, { parent := u2.parent.set! ra.toNat rb, size := u2.size.set! rb.toNat (sa + sb) })
    else
      (true, { parent := u2.parent.set! rb.toNat ra, size := u2.size.set! ra.toNat (sa + sb) })

end UF

structure WEdge where
  u : USize
  v : USize
  w : USize
deriving Inhabited

def genEdges (n m : USize) : Array WEdge := Id.run do
  let mut s : UInt64 := 0x9E3779B97F4A7C15
  let mut es := Array.mkEmpty m.toNat
  let mut i : USize := 0
  while i < m do
    s := s * 6364136223846793005 + 1442695040888963407
    let a := (s >>> 33).toUSize % n
    s := s * 6364136223846793005 + 1442695040888963407
    let b := (s >>> 33).toUSize % n
    s := s * 6364136223846793005 + 1442695040888963407
    es := es.push ⟨a, b, (s >>> 40).toUSize % 10000⟩
    i := i + 1
  return es

def kruskal (n : USize) (es : Array WEdge) : USize × USize := Id.run do
  let sorted := es.qsort fun a b => a.w < b.w || (a.w == b.w && (a.u < b.u || (a.u == b.u && a.v < b.v)))
  let mut uf := UF.create n
  let mut total : USize := 0
  let mut used : USize := 0
  for e in sorted do
    let (merged, uf') := uf.union e.u e.v
    uf := uf'
    if merged then
      total := total + e.w
      used := used + 1
  return (total, used)

def componentCurve (n : USize) (es : Array WEdge) (step : USize) : USize := Id.run do
  let mut uf := UF.create n
  let mut comps := n
  let mut acc : USize := 0
  let mut i : USize := 0
  while i < es.usize do
    let e := es[i.toNat]!
    let (merged, uf') := uf.union e.u e.v
    uf := uf'
    if merged then comps := comps - 1
    if i % step == 0 then acc := (acc * 31 + comps) % 1000000007
    i := i + 1
  return acc

def main (args : List String) : IO UInt32 := do
  let n := ((args.head?.bind String.toNat?).getD 100000).toUSize
  let t0 ← IO.monoNanosNow
  let es := genEdges n (n * 4)
  let (total, used) := kruskal n es
  let curve := componentCurve n es 1000
  let t1 ← IO.monoNanosNow
  IO.println s!"{total * 1000003 + used * 31 + curve} {used} {t1 - t0}"
  return 0
