// JSON parse and query: build the text of N coordinate records, parse it with a recursive-descent parser into a tree, then
// sum the coordinates, the name lengths and the node count. Same parser and data as ../c/main.c. A value is nil, bool, int64,
// string, []any or []Member; errors are returned.
package main

import (
	"fmt"
	"os"
	"strconv"
	"strings"
	"unicode/utf8"
)

type Member struct {
	key string
	val any
}

type Parser struct {
	in  string
	pos int
}

func (p *Parser) peek() int {
	if p.pos < len(p.in) {
		return int(p.in[p.pos])
	}
	return -1
}

func (p *Parser) fail(msg string) error { return fmt.Errorf("%s at offset %d", msg, p.pos) }

func (p *Parser) skipWs() {
	for c := p.peek(); c == ' ' || c == '\n' || c == '\t' || c == '\r'; c = p.peek() {
		p.pos++
	}
}

func (p *Parser) expect(c byte) error {
	if p.peek() != int(c) {
		return p.fail("unexpected character")
	}
	p.pos++
	return nil
}

func (p *Parser) keyword(kw string, v any) (any, error) {
	for i := 0; i < len(kw); i++ {
		if err := p.expect(kw[i]); err != nil {
			return nil, err
		}
	}
	return v, nil
}

func (p *Parser) hex4() (rune, error) {
	if p.pos+4 > len(p.in) {
		return 0, p.fail("bad hex digit")
	}
	v, err := strconv.ParseUint(p.in[p.pos:p.pos+4], 16, 32)
	if err != nil {
		return 0, p.fail("bad hex digit")
	}
	p.pos += 4
	return rune(v), nil
}

func (p *Parser) str() (string, error) {
	if err := p.expect('"'); err != nil {
		return "", err
	}
	var acc []byte
	for {
		c := p.peek()
		if c < 0 {
			return "", p.fail("unterminated string")
		}
		p.pos++
		switch c {
		case '"':
			return string(acc), nil
		case '\\':
			e := p.peek()
			p.pos++
			switch e {
			case 'n':
				acc = append(acc, '\n')
			case 't':
				acc = append(acc, '\t')
			case 'r':
				acc = append(acc, '\r')
			case '"', '\\', '/':
				acc = append(acc, byte(e))
			case 'u':
				r, err := p.hex4()
				if err != nil {
					return "", err
				}
				acc = utf8.AppendRune(acc, r)
			default:
				return "", p.fail("bad escape")
			}
		default:
			acc = append(acc, byte(c))
		}
	}
}

func (p *Parser) number() (any, error) {
	neg := p.peek() == '-'
	if neg {
		p.pos++
	}
	var v int64
	n := 0
	for c := p.peek(); c >= '0' && c <= '9'; c = p.peek() {
		v = v*10 + int64(c-'0')
		n++
		p.pos++
	}
	if n == 0 {
		return nil, p.fail("expected digits")
	}
	if neg {
		v = -v
	}
	return v, nil
}

func (p *Parser) array() (any, error) {
	acc := []any{}
	for {
		p.skipWs()
		if p.peek() == ']' {
			p.pos++
			return acc, nil
		}
		v, err := p.value()
		if err != nil {
			return nil, err
		}
		acc = append(acc, v)
		p.skipWs()
		if c := p.peek(); c == ',' {
			p.pos++
		} else if c != ']' {
			return nil, p.fail("expected ',' or ']'")
		}
	}
}

func (p *Parser) object() (any, error) {
	acc := []Member{}
	for {
		p.skipWs()
		if p.peek() == '}' {
			p.pos++
			return acc, nil
		}
		k, err := p.str()
		if err != nil {
			return nil, err
		}
		p.skipWs()
		if err := p.expect(':'); err != nil {
			return nil, err
		}
		v, err := p.value()
		if err != nil {
			return nil, err
		}
		acc = append(acc, Member{k, v})
		p.skipWs()
		if c := p.peek(); c == ',' {
			p.pos++
		} else if c != '}' {
			return nil, p.fail("expected ',' or '}'")
		}
	}
}

func (p *Parser) value() (any, error) {
	p.skipWs()
	switch c := p.peek(); {
	case c < 0:
		return nil, p.fail("unexpected end of input")
	case c == 'n':
		return p.keyword("null", nil)
	case c == 't':
		return p.keyword("true", true)
	case c == 'f':
		return p.keyword("false", false)
	case c == '"':
		return p.str()
	case c == '[':
		p.pos++
		return p.array()
	case c == '{':
		p.pos++
		return p.object()
	case c == '-' || c >= '0' && c <= '9':
		return p.number()
	}
	return nil, p.fail("unexpected character")
}

func parse(s string) (any, error) {
	p := Parser{s, 0}
	v, err := p.value()
	if err != nil {
		return nil, err
	}
	p.skipWs()
	if p.peek() >= 0 {
		return nil, p.fail("trailing input")
	}
	return v, nil
}

func get(j any, key string) (any, error) {
	if kvs, ok := j.([]Member); ok {
		for i := range kvs {
			if kvs[i].key == key {
				return kvs[i].val, nil
			}
		}
	}
	return nil, fmt.Errorf("no key %s", key)
}

func count(j any) int {
	n := 1
	switch j := j.(type) {
	case []any:
		for _, x := range j {
			n += count(x)
		}
	case []Member:
		for i := range j {
			n += count(j[i].val)
		}
	}
	return n
}

func generate(n int) string {
	rng := uint64(42)
	next := func() int64 {
		rng = rng*6364136223846793005 + 1442695040888963407
		return int64(rng >> 33)
	}
	var s strings.Builder
	s.WriteString(`{"coordinates":[`)
	for i := 0; i < n; i++ {
		if i > 0 {
			s.WriteString(",")
		}
		x, y, z, k := next()%200000-100000, next()%200000-100000, next()%200000-100000, next()%1000
		fmt.Fprintf(&s, "\n  {\"x\": %d, \"y\": %d, \"z\": %d, \"name\": \"n%d\\t\\\"q\\\"\", \"opts\": {\"1\": [1, true, null]}}", x, y, z, k)
	}
	s.WriteString("\n], \"info\": \"some info\"}")
	return s.String()
}

func run(n int) (string, error) {
	root, err := parse(generate(n))
	if err != nil {
		return "", err
	}
	cs, err := get(root, "coordinates")
	if err != nil {
		return "", err
	}
	coords, ok := cs.([]any)
	if !ok {
		return "", fmt.Errorf("coordinates is not an array")
	}
	var sx, sy, sz int64
	names := 0
	for _, c := range coords {
		var v [3]int64
		for i, key := range [3]string{"x", "y", "z"} {
			f, err := get(c, key)
			if err != nil {
				return "", err
			}
			if v[i], ok = f.(int64); !ok {
				return "", fmt.Errorf("bad record")
			}
		}
		f, err := get(c, "name")
		if err != nil {
			return "", err
		}
		name, ok := f.(string)
		if !ok {
			return "", fmt.Errorf("bad record")
		}
		sx, sy, sz, names = sx+v[0], sy+v[1], sz+v[2], names+len(name)
	}
	return fmt.Sprintf("%d %d %d %d %d %d", n, sx, sy, sz, names, count(root)), nil
}

func main() {
	n := 1000
	if len(os.Args) > 1 {
		n, _ = strconv.Atoi(os.Args[1])
	}
	line, err := run(n)
	if err != nil {
		fmt.Fprintln(os.Stderr, "error:", err)
		os.Exit(1)
	}
	fmt.Println(line)
}
