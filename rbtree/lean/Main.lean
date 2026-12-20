/-! Red-black tree: N insertions, then a fold. From Koka's test/bench/lean/rbtree.lean (Leonardo de Moura, Apache 2.0; the
Lean 4 benchmark of 2019); changed: today's syntax, N is the argument (was 4200000). See SOURCES.md. -/
inductive Color where
  | red | black

inductive Tree where
  | leaf : Tree
  | node (color : Color) (lchild : Tree) (key : Nat) (val : Bool) (rchild : Tree) : Tree

open Color Tree

def fold (f : Nat → Bool → Nat → Nat) : Tree → Nat → Nat
  | leaf, b => b
  | node _ l k v r, b => fold f r (f k v (fold f l b))

@[inline]
def balance1 : Nat → Bool → Tree → Tree → Tree
  | kv, vv, t, node _ (node red l kx vx r₁) ky vy r₂ => node red (node black l kx vx r₁) ky vy (node black r₂ kv vv t)
  | kv, vv, t, node _ l₁ ky vy (node red l₂ kx vx r) => node red (node black l₁ ky vy l₂) kx vx (node black r kv vv t)
  | kv, vv, t, node _ l ky vy r => node black (node red l ky vy r) kv vv t
  | _, _, _, _ => leaf

@[inline]
def balance2 : Tree → Nat → Bool → Tree → Tree
  | t, kv, vv, node _ (node red l kx₁ vx₁ r₁) ky vy r₂ => node red (node black t kv vv l) kx₁ vx₁ (node black r₁ ky vy r₂)
  | t, kv, vv, node _ l₁ ky vy (node red l₂ kx₂ vx₂ r₂) => node red (node black t kv vv l₁) ky vy (node black l₂ kx₂ vx₂ r₂)
  | t, kv, vv, node _ l ky vy r => node black t kv vv (node red l ky vy r)
  | _, _, _, _ => leaf

def isRed : Tree → Bool
  | node red .. => true
  | _ => false

def ins : Tree → Nat → Bool → Tree
  | leaf, kx, vx => node red leaf kx vx leaf
  | node red a ky vy b, kx, vx =>
    if kx < ky then node red (ins a kx vx) ky vy b
    else if kx = ky then node red a kx vx b
    else node red a ky vy (ins b kx vx)
  | node black a ky vy b, kx, vx =>
    if kx < ky then
      (if isRed a then balance1 ky vy b (ins a kx vx)
       else node black (ins a kx vx) ky vy b)
    else if kx = ky then node black a kx vx b
    else if isRed b then balance2 a ky vy (ins b kx vx)
    else node black a ky vy (ins b kx vx)

def setBlack : Tree → Tree
  | node _ l k v r => node black l k v r
  | e => e

def insert (t : Tree) (k : Nat) (v : Bool) : Tree :=
  if isRed t then setBlack (ins t k v)
  else ins t k v

def mkMapAux : Nat → Tree → Tree
  | 0, m => m
  | n+1, m => mkMapAux n (insert m n (n % 10 = 0))

def mkMap (n : Nat) := mkMapAux n leaf

def main (args : List String) : IO Unit := do
  let n := (args.head?.bind String.toNat?).getD 4200000
  let m := mkMap n
  let v := fold (fun _ v r => if v then r + 1 else r) m 0
  IO.println (toString v)
