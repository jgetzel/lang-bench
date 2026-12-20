/-! Constant folding: build an expression of depth N, reassociate it to the right, fold constants, evaluate before and after.
Ported from Koka's test/bench/haskell/cfold.hs (from Lean 4's const_fold benchmark of 2019; neither suite has the Lean source
today). `v - 1` on naturals is its `max (v-1) 0`. Needs a deep stack: see the spec. -/
inductive Expr where
  | var : Nat → Expr
  | val : Nat → Expr
  | add : Expr → Expr → Expr
  | mul : Expr → Expr → Expr

open Expr

def mkExpr : Nat → Nat → Expr
  | 0, v => if v == 0 then var 1 else val v
  | n + 1, v => add (mkExpr n (v + 1)) (mkExpr n (v - 1))

def appendAdd : Expr → Expr → Expr
  | add e₁ e₂, e₃ => add e₁ (appendAdd e₂ e₃)
  | e₁, e₂ => add e₁ e₂

def appendMul : Expr → Expr → Expr
  | mul e₁ e₂, e₃ => mul e₁ (appendMul e₂ e₃)
  | e₁, e₂ => mul e₁ e₂

def reassoc : Expr → Expr
  | add e₁ e₂ =>
    let e₁' := reassoc e₁
    let e₂' := reassoc e₂
    appendAdd e₁' e₂'
  | mul e₁ e₂ =>
    let e₁' := reassoc e₁
    let e₂' := reassoc e₂
    appendMul e₁' e₂'
  | e => e

def constFolding : Expr → Expr
  | add e₁ e₂ =>
    match constFolding e₁, constFolding e₂ with
    | val a, val b => val (a + b)
    | val a, add e (val b) => add (val (a + b)) e
    | val a, add (val b) e => add (val (a + b)) e
    | e₁', e₂' => add e₁' e₂'
  | mul e₁ e₂ =>
    match constFolding e₁, constFolding e₂ with
    | val a, val b => val (a * b)
    | val a, mul e (val b) => mul (val (a * b)) e
    | val a, mul (val b) e => mul (val (a * b)) e
    | e₁', e₂' => mul e₁' e₂'
  | e => e

def eval : Expr → Nat
  | var _ => 0
  | val v => v
  | add l r => eval l + eval r
  | mul l r => eval l * eval r

def main (args : List String) : IO Unit := do
  let n := (args.head?.bind String.toNat?).getD 20
  let e := mkExpr n 1
  let v₁ := eval e
  let v₂ := eval (constFolding (reassoc e))
  IO.println s!"{v₁} {v₂}"
