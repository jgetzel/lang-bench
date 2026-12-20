import Std.Data.HashMap
open Std

inductive Expr
  | lit (n : UInt64)
  | var (k : Nat)
  | add (a b : Expr)
  | mul (a b : Expr)
  | ifz (c t e : Expr)
  | letE (k : Nat) (v b : Expr)
  | call (a : Expr)

instance : Inhabited Expr := ⟨.lit 0⟩

def fnv (h v : UInt64) : UInt64 := (h ^^^ v) * 1099511628211

def P : Nat := 100
def T : Nat := 101
def G : Nat := 24

def fbody : Expr :=
  .ifz (.var P) (.var 0)
    (.letE T (.add (.var 1) (.mul (.var P) (.var 5)))
      (.add (.add (.var T) (.var 20)) (.call (.add (.var P) (.lit 0xFFFFFFFFFFFFFFFF)))))

def glob (k : Nat) : UInt64 := k.toUInt64 * 7 + 3

def capH : HashMap Nat UInt64 := Id.run do
  let mut m := {}
  for k in [0:G] do m := m.insert k (glob k)
  return m

def capC : List (Nat × UInt64) := Id.run do
  let mut m := []
  for k in [0:G] do m := (k, glob k) :: m
  return m

partial def evalH (cap : HashMap Nat UInt64) (env : HashMap Nat UInt64) (e : Expr) : UInt64 :=
  match e with
  | .lit n => n
  | .var k => env.getD k 0
  | .add a b => evalH cap env a + evalH cap env b
  | .mul a b => evalH cap env a * evalH cap env b
  | .ifz c t f => if evalH cap env c == 0 then evalH cap env t else evalH cap env f
  | .letE k v b => evalH cap (env.insert k (evalH cap env v)) b
  | .call a => evalH cap (cap.insert P (evalH cap env a)) fbody

partial def evalC (cap : List (Nat × UInt64)) (env : List (Nat × UInt64)) (e : Expr) : UInt64 :=
  match e with
  | .lit n => n
  | .var k => (env.lookup k).getD 0
  | .add a b => evalC cap env a + evalC cap env b
  | .mul a b => evalC cap env a * evalC cap env b
  | .ifz c t f => if evalC cap env c == 0 then evalC cap env t else evalC cap env f
  | .letE k v b => evalC cap ((k, evalC cap env v) :: env) b
  | .call a => evalC cap ((P, evalC cap env a) :: cap) fbody

def main (args : List String) : IO Unit := do
  let [mode, reps, depth] := args | throw (IO.userError "usage: Scopes MODE REPS DEPTH")
  let (reps, depth) := (reps.toNat!, depth.toNat!)
  let mut acc : UInt64 := 0
  match mode with
  | "hash" =>
    for r in [0:reps] do
      acc := fnv acc (evalH capH capH (.call (.lit (depth + r % 5).toUInt64)))
  | "chain" =>
    for r in [0:reps] do
      acc := fnv acc (evalC capC capC (.call (.lit (depth + r % 5).toUInt64)))
  | _ => throw (IO.userError s!"unknown mode {mode}")
  IO.println acc
