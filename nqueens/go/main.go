// n-queens with lists: all solutions, built row by row as cons lists that share their tails. Ported from Koka's
// test/bench/haskell/nqueens.hs.
package main

import (
	"fmt"
	"os"
	"strconv"
)

type List[T any] struct {
	head T
	tail *List[T]
}

func safe(queen, diag int, xs *List[int]) bool {
	for ; xs != nil; xs, diag = xs.tail, diag+1 {
		q := xs.head
		if queen == q || queen == q+diag || queen == q-diag {
			return false
		}
	}
	return true
}

func appendSafe(k int, soln *List[int], solns *List[*List[int]]) *List[*List[int]] {
	for ; k > 0; k-- {
		if safe(k, 1, soln) {
			solns = &List[*List[int]]{&List[int]{k, soln}, solns}
		}
	}
	return solns
}

func extend(n int, acc, solns *List[*List[int]]) *List[*List[int]] {
	for ; solns != nil; solns = solns.tail {
		acc = appendSafe(n, solns.head, acc)
	}
	return acc
}

func findSolutions(n, k int) *List[*List[int]] {
	if k == 0 {
		return &List[*List[int]]{nil, nil}
	}
	return extend(n, nil, findSolutions(n, k-1))
}

func main() {
	n := 13
	if len(os.Args) > 1 {
		n, _ = strconv.Atoi(os.Args[1])
	}
	count := 0
	for s := findSolutions(n, n); s != nil; s = s.tail {
		count++
	}
	fmt.Println(count)
}
