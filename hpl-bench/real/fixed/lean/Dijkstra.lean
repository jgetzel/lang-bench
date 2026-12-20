structure Rng where
  s : UInt64

namespace Rng
def next (r : Rng) : Rng × UInt64 :=
  let s := r.s * 6364136223846793005 + 1442695040888963407
  (⟨s⟩, s >>> 33)
end Rng

structure Edge where
  to : USize
  w : USize

structure Graph where
  n : USize
  adj : Array (Array Edge)

def genGraph (n deg : USize) (seed : UInt64) : Graph := Id.run do
  let mut adj : Array (Array Edge) := Array.replicate n.toNat #[]
  let mut r : Rng := ⟨seed⟩
  let mut u : USize := 0
  while u < n do
    let mut j : USize := 0
    while j < deg do
      let (r1, a) := r.next
      let (r2, b) := r1.next
      r := r2
      let v := a.toUSize % n
      let w := b.toUSize % 100 + 1
      adj := adj.modify u.toNat (·.push ⟨v, w⟩)
      adj := adj.modify v.toNat (·.push ⟨u, w⟩)
      j := j + 1
    u := u + 1
  return { n, adj }

structure Heap where
  data : Array (USize × USize) := #[]

namespace Heap

def push (h : Heap) (x : USize × USize) : Heap := Id.run do
  let mut a := h.data.push x
  let mut i := a.usize - 1
  while i > 0 do
    let p := (i - 1) / 2
    if a[i.toNat]!.1 < a[p.toNat]!.1 then
      a := a.swapIfInBounds i.toNat p.toNat
      i := p
    else break
  return ⟨a⟩

def pop? (h : Heap) : Option ((USize × USize) × Heap) :=
  let ⟨d⟩ := h
  if d.isEmpty then none else
  let top := d[0]!
  let last := d.back!
  let a0 := d.pop
  if a0.isEmpty then some (top, ⟨a0⟩) else Id.run do
    let mut a := a0.set! 0 last
    let mut i : USize := 0
    let n := a.usize
    repeat
      let l := 2 * i + 1
      let r := l + 1
      let mut m := i
      if l < n && a[l.toNat]!.1 < a[m.toNat]!.1 then m := l
      if r < n && a[r.toNat]!.1 < a[m.toNat]!.1 then m := r
      if m == i then break
      a := a.swapIfInBounds i.toNat m.toNat
      i := m
    return some (top, ⟨a⟩)

end Heap

def inf : USize := 1000000000

def relax (es : Array Edge) (d : USize) (dist : Array USize) (heap : Heap) : Array USize × Heap := Id.run do
  let mut dist := dist
  let mut heap := heap
  for e in es do
    let nd := d + e.w
    if nd < dist[e.to.toNat]! then
      dist := dist.set! e.to.toNat nd
      heap := heap.push (nd, e.to)
  return (dist, heap)

partial def loop (g : Graph) (dist : Array USize) (heap : Heap) : Array USize :=
  match heap.pop? with
  | none => dist
  | some ((d, u), heap') =>
    if d > dist[u.toNat]! then loop g dist heap'
    else
      let (dist', heap'') := relax g.adj[u.toNat]! d dist heap'
      loop g dist' heap''

def dijkstra (g : Graph) (src : USize) : Array USize :=
  loop g ((Array.replicate g.n.toNat inf).set! src.toNat 0) (Heap.push {} (0, src))

def main (args : List String) : IO UInt32 := do
  let n := ((args.head?.bind String.toNat?).getD 20000).toUSize
  let t0 ← IO.monoNanosNow
  let g := genGraph n 4 12345
  let mut h : UInt64 := 1469598103934665603
  let mut reach : USize := 0
  let mut k : USize := 0
  while k < 8 do
    let d := dijkstra g (k * 7919 % n)
    for x in d do
      if x < inf then
        reach := reach + 1
        h := (h ^^^ x.toUInt64) * 1099511628211
    k := k + 1
  let t1 ← IO.monoNanosNow
  IO.println s!"{h} {reach} {t1 - t0}"
  return 0
