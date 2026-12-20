// Symbolic derivative. Ported from Koka's test/bench/haskell/deriv.hs: one struct type per constructor behind an interface.
package main

import (
	"fmt"
	"os"
	"strconv"
)

type Expr interface{}
type Val struct{ n int64 }
type Var struct{ name string }
type Add struct{ f, g Expr }
type Mul struct{ f, g Expr }
type Pow struct{ f, g Expr }
type Ln struct{ f Expr }

func isVal(e Expr, n int64) bool { v, ok := e.(*Val); return ok && v.n == n }

func pown(a, n int64) int64 {
	if n == 0 {
		return 1
	}
	if n == 1 {
		return a
	}
	b := pown(a, n/2)
	if n%2 == 0 {
		return b * b
	}
	return b * b * a
}

func add(f, g Expr) Expr {
	fv, fIsVal := f.(*Val)
	gv, gIsVal := g.(*Val)
	if fIsVal && gIsVal {
		return &Val{fv.n + gv.n}
	}
	if fIsVal && fv.n == 0 {
		return g
	}
	if gIsVal && gv.n == 0 {
		return f
	}
	if gIsVal {
		return add(g, f)
	}
	if ga, ok := g.(*Add); ok {
		if m, ok := ga.f.(*Val); ok {
			if fIsVal {
				return add(&Val{fv.n + m.n}, ga.g)
			}
			return add(m, add(f, ga.g))
		}
	}
	if fa, ok := f.(*Add); ok {
		return add(fa.f, add(fa.g, g))
	}
	return &Add{f, g}
}

func mul(f, g Expr) Expr {
	fv, fIsVal := f.(*Val)
	gv, gIsVal := g.(*Val)
	if fIsVal && gIsVal {
		return &Val{fv.n * gv.n}
	}
	if fIsVal && fv.n == 0 || gIsVal && gv.n == 0 {
		return &Val{0}
	}
	if fIsVal && fv.n == 1 {
		return g
	}
	if gIsVal && gv.n == 1 {
		return f
	}
	if gIsVal {
		return mul(g, f)
	}
	if gm, ok := g.(*Mul); ok {
		if m, ok := gm.f.(*Val); ok {
			if fIsVal {
				return mul(&Val{fv.n * m.n}, gm.g)
			}
			return mul(m, mul(f, gm.g))
		}
	}
	if fm, ok := f.(*Mul); ok {
		return mul(fm.f, mul(fm.g, g))
	}
	return &Mul{f, g}
}

func pow(f, g Expr) Expr {
	fv, fIsVal := f.(*Val)
	gv, gIsVal := g.(*Val)
	if fIsVal && gIsVal {
		return &Val{pown(fv.n, gv.n)}
	}
	if gIsVal && gv.n == 0 {
		return &Val{1}
	}
	if gIsVal && gv.n == 1 {
		return f
	}
	if fIsVal && fv.n == 0 {
		return &Val{0}
	}
	return &Pow{f, g}
}

func ln(f Expr) Expr {
	if isVal(f, 1) {
		return &Val{0}
	}
	return &Ln{f}
}

func d(x string, e Expr) Expr {
	switch e := e.(type) {
	case *Val:
		return &Val{0}
	case *Var:
		if e.name == x {
			return &Val{1}
		}
		return &Val{0}
	case *Add:
		return add(d(x, e.f), d(x, e.g))
	case *Mul:
		return add(mul(e.f, d(x, e.g)), mul(e.g, d(x, e.f)))
	case *Pow:
		return mul(pow(e.f, e.g), add(mul(mul(e.g, d(x, e.f)), pow(e.f, &Val{-1})), mul(ln(e.f), d(x, e.g))))
	case *Ln:
		return mul(d(x, e.f), pow(e.f, &Val{-1}))
	}
	panic("unreachable")
}

func count(e Expr) int64 {
	switch e := e.(type) {
	case *Add:
		return count(e.f) + count(e.g)
	case *Mul:
		return count(e.f) + count(e.g)
	case *Pow:
		return count(e.f) + count(e.g)
	case *Ln:
		return count(e.f)
	}
	return 1
}

func main() {
	n := 10
	if len(os.Args) > 1 {
		n, _ = strconv.Atoi(os.Args[1])
	}
	var x Expr = &Var{"x"}
	f := pow(x, x)
	for i := 1; i <= n; i++ {
		f = d("x", f)
		fmt.Printf("%d count: %d\n", i, count(f))
	}
}
