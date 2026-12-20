// Red-black tree: N insertions, then a fold. Ported from Koka's test/bench/haskell/rbtree.hs: persistent, every insertion
// copies the path and the collector takes the old nodes.
package main

import (
	"fmt"
	"os"
	"strconv"
)

type Tree struct {
	red   bool
	left  *Tree
	key   int
	val   bool
	right *Tree
}

func isRed(t *Tree) bool { return t != nil && t.red }

func balance1(kv int, vv bool, t, n *Tree) *Tree {
	if n == nil {
		return nil
	}
	if l := n.left; isRed(l) {
		return &Tree{true, &Tree{false, l.left, l.key, l.val, l.right}, n.key, n.val, &Tree{false, n.right, kv, vv, t}}
	}
	if r := n.right; isRed(r) {
		return &Tree{true, &Tree{false, n.left, n.key, n.val, r.left}, r.key, r.val, &Tree{false, r.right, kv, vv, t}}
	}
	return &Tree{false, &Tree{true, n.left, n.key, n.val, n.right}, kv, vv, t}
}

func balance2(t *Tree, kv int, vv bool, n *Tree) *Tree {
	if n == nil {
		return nil
	}
	if l := n.left; isRed(l) {
		return &Tree{true, &Tree{false, t, kv, vv, l.left}, l.key, l.val, &Tree{false, l.right, n.key, n.val, n.right}}
	}
	if r := n.right; isRed(r) {
		return &Tree{true, &Tree{false, t, kv, vv, n.left}, n.key, n.val, &Tree{false, r.left, r.key, r.val, r.right}}
	}
	return &Tree{false, t, kv, vv, &Tree{true, n.left, n.key, n.val, n.right}}
}

func ins(t *Tree, kx int, vx bool) *Tree {
	if t == nil {
		return &Tree{true, nil, kx, vx, nil}
	}
	if t.red {
		if kx < t.key {
			return &Tree{true, ins(t.left, kx, vx), t.key, t.val, t.right}
		} else if t.key < kx {
			return &Tree{true, t.left, t.key, t.val, ins(t.right, kx, vx)}
		}
		return &Tree{true, t.left, kx, vx, t.right}
	}
	if kx < t.key {
		if isRed(t.left) {
			return balance1(t.key, t.val, t.right, ins(t.left, kx, vx))
		}
		return &Tree{false, ins(t.left, kx, vx), t.key, t.val, t.right}
	} else if t.key < kx {
		if isRed(t.right) {
			return balance2(t.left, t.key, t.val, ins(t.right, kx, vx))
		}
		return &Tree{false, t.left, t.key, t.val, ins(t.right, kx, vx)}
	}
	return &Tree{false, t.left, kx, vx, t.right}
}

func setBlack(t *Tree) *Tree {
	if t == nil {
		return nil
	}
	return &Tree{false, t.left, t.key, t.val, t.right}
}

func insert(t *Tree, k int, v bool) *Tree {
	if isRed(t) {
		return setBlack(ins(t, k, v))
	}
	return ins(t, k, v)
}

func fold(f func(int, bool, int) int, t *Tree, b int) int {
	if t == nil {
		return b
	}
	return fold(f, t.right, f(t.key, t.val, fold(f, t.left, b)))
}

func main() {
	n := 4200000
	if len(os.Args) > 1 {
		n, _ = strconv.Atoi(os.Args[1])
	}
	var m *Tree
	for n > 0 {
		n--
		m = insert(m, n, n%10 == 0)
	}
	fmt.Println(fold(func(_ int, v bool, r int) int {
		if v {
			return r + 1
		}
		return r
	}, m, 0))
}
