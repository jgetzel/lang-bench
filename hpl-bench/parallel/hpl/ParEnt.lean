import LeanerPar
open LeanerPar

structure Entity where
  x : Float
  y : Float
  vx : Float
  vy : Float
  hp : UInt32
  kind : UInt8
  deriving Inhabited

def W : Float := 1000.0
def DT : Float := 1.0 / 60.0

def bounce (p v : Float) : Float × Float :=
  let q := p + v * DT
  if q < 0.0 then (-q, -v) else if q >= W then (2.0 * W - q, -v) else (q, v)

@[inline] def upd (e : Entity) : Entity :=
  let (x, vx) := bounce e.x e.vx
  let (y, vy) := bounce e.y e.vy
  { e with x := x, y := y, vx := vx, vy := vy }

@[noinline] def integrateS (es : Array Entity) : Array Entity := es.map upd
@[noinline] def integrateP (es : Array Entity) : Array Entity := es.parMap upd

def next (s : UInt64) : UInt64 := s * 6364136223846793005 + 1442695040888963407
def unit (s : UInt64) : Float := (s >>> 11).toFloat / 9007199254740992.0
def mix (h v : UInt64) : UInt64 := (h ^^^ v) * 1099511628211

@[noinline] def gen (n : Nat) : Array Entity := Id.run do
  let mut s : UInt64 := 88172645463325252
  let mut es := Array.mkEmpty n
  for i in [0:n] do
    s := next s; let a := unit s; s := next s; let b := unit s; s := next s; let c := unit s; s := next s; let d := unit s
    es := es.push { x := a * W, y := b * W, vx := (c - 0.5) * 120.0, vy := (d - 0.5) * 120.0, hp := 60, kind := (i % 4).toUInt8 }
  return es

@[noinline] def run (par : Bool) (es : Array Entity) (frames : Nat) : Array Entity := Id.run do
  let mut es := es
  for _ in [0:frames] do
    es := if par then integrateP es else integrateS es
  return es

@[noinline] def checksum (es : Array Entity) : UInt64 :=
  es.foldl (fun h e => mix (mix (mix (mix h e.x.toBits) e.y.toBits) e.vx.toBits) e.vy.toBits) 14695981039346656037

def main (args : List String) : IO UInt32 := do
  let n := (args.getD 1 "20000").toNat!
  let frames := (args.getD 2 "1000").toNat!
  let es := gen n
  let t0 ← IO.monoNanosNow
  let r := run (args.head? == some "par") es frames
  let ck := checksum r
  let t1 ← IO.monoNanosNow
  IO.println s!"{ck} {t1 - t0}"
  return 0
