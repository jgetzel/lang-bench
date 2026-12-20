// Brainfuck interpreter: parse the program file into a tree of operations, run it on a growing tape of ints, print the
// checksum of what it printed. The design of kostya/benchmarks brainfuck/go/bf/bf.go (its quiet mode), without its
// start/stop notification over a socket and its self-test.
package main

import (
	"fmt"
	"os"
)

const (
	opInc = iota
	opMove
	opLoop
	opPrint
)

type Op struct {
	kind int
	val  int
	loop []Op
}

func parse(code []byte, i int) ([]Op, int) {
	var ops []Op
	for i < len(code) {
		c := code[i]
		i++
		switch c {
		case '+':
			ops = append(ops, Op{opInc, 1, nil})
		case '-':
			ops = append(ops, Op{opInc, -1, nil})
		case '>':
			ops = append(ops, Op{opMove, 1, nil})
		case '<':
			ops = append(ops, Op{opMove, -1, nil})
		case '.':
			ops = append(ops, Op{opPrint, 0, nil})
		case '[':
			var loop []Op
			loop, i = parse(code, i)
			ops = append(ops, Op{opLoop, 0, loop})
		case ']':
			return ops, i
		}
	}
	return ops, i
}

type Machine struct {
	tape       []int32
	pos        int
	sum1, sum2 int32
}

func (m *Machine) eval(ops []Op) {
	for i := range ops {
		op := &ops[i]
		switch op.kind {
		case opInc:
			m.tape[m.pos] += int32(op.val)
		case opMove:
			m.pos += op.val
			if m.pos >= len(m.tape) {
				m.tape = append(m.tape, make([]int32, len(m.tape))...)
			}
		case opLoop:
			for m.tape[m.pos] != 0 {
				m.eval(op.loop)
			}
		case opPrint:
			m.sum1 = (m.sum1 + m.tape[m.pos]) % 255
			m.sum2 = (m.sum2 + m.sum1) % 255
		}
	}
}

func main() {
	if len(os.Args) < 2 {
		fmt.Fprintln(os.Stderr, "usage: bf FILE")
		os.Exit(1)
	}
	code, err := os.ReadFile(os.Args[1])
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	ops, _ := parse(code, 0)
	m := Machine{tape: make([]int32, 1)}
	m.eval(ops)
	fmt.Printf("Output checksum: %d\n", (m.sum2<<8)|m.sum1)
}
