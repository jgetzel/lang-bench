// Constant folding: build an expression of depth N, reassociate it to the right, fold constants, evaluate before and after.
// Ported from Koka's test/bench/haskell/cfold.hs: one struct type per constructor behind an interface.
package main

import (
	"fmt"
	"os"
	"strconv"
)

type Expr interface{}
type Var struct{ v int64 }
type Val struct{ v int64 }
type Add struct{ l, r Expr }
type Mul struct{ l, r Expr }

func mkExpr(n, v int64) Expr {
	if n == 0 {
		if v == 0 {
			return &Var{1}
		}
		return &Val{v}
	}
	return &Add{mkExpr(n-1, v+1), mkExpr(n-1, max(v-1, 0))}
}

func appendAdd(e1, e3 Expr) Expr {
	if a, ok := e1.(*Add); ok {
		return &Add{a.l, appendAdd(a.r, e3)}
	}
	return &Add{e1, e3}
}

func appendMul(e1, e3 Expr) Expr {
	if m, ok := e1.(*Mul); ok {
		return &Mul{m.l, appendMul(m.r, e3)}
	}
	return &Mul{e1, e3}
}

func reassoc(e Expr) Expr {
	switch e := e.(type) {
	case *Add:
		return appendAdd(reassoc(e.l), reassoc(e.r))
	case *Mul:
		return appendMul(reassoc(e.l), reassoc(e.r))
	}
	return e
}

func constFolding(e Expr) Expr {
	switch e := e.(type) {
	case *Add:
		e1, e2 := constFolding(e.l), constFolding(e.r)
		if a, ok := e1.(*Val); ok {
			switch b := e2.(type) {
			case *Val:
				return &Val{a.v + b.v}
			case *Add:
				if c, ok := b.r.(*Val); ok {
					return &Add{&Val{a.v + c.v}, b.l}
				}
				if c, ok := b.l.(*Val); ok {
					return &Add{&Val{a.v + c.v}, b.r}
				}
			}
		}
		return &Add{e1, e2}
	case *Mul:
		e1, e2 := constFolding(e.l), constFolding(e.r)
		if a, ok := e1.(*Val); ok {
			switch b := e2.(type) {
			case *Val:
				return &Val{a.v * b.v}
			case *Mul:
				if c, ok := b.r.(*Val); ok {
					return &Mul{&Val{a.v * c.v}, b.l}
				}
				if c, ok := b.l.(*Val); ok {
					return &Mul{&Val{a.v * c.v}, b.r}
				}
			}
		}
		return &Mul{e1, e2}
	}
	return e
}

func eval(e Expr) int64 {
	switch e := e.(type) {
	case *Val:
		return e.v
	case *Add:
		return eval(e.l) + eval(e.r)
	case *Mul:
		return eval(e.l) * eval(e.r)
	}
	return 0
}

func main() {
	n := 20
	if len(os.Args) > 1 {
		n, _ = strconv.Atoi(os.Args[1])
	}
	e := mkExpr(int64(n), 1)
	v1 := eval(e)
	v2 := eval(constFolding(reassoc(e)))
	fmt.Println(v1, v2)
}
