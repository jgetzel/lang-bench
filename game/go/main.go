// Entity simulation ("bunnymark" without drawing): see ../c/main.c. Plain structs in slices, updated in place.
package main

import (
	"fmt"
	"math"
	"os"
	"strconv"
)

type Ent struct {
	x, y, vx, vy, t float32
	kind            uint32 // 0 empty slot, 8 ball
}

const (
	LW = 80
	LH = 18
)

// variables, not constants: Go folds constant expressions exactly, and the other languages multiply in float32
var T, BS, DT float32 = 32.0, 6.0, float32(1.0) / float32(120.0)

func rnd(r uint32) uint32 {
	r ^= r << 13
	r ^= r >> 17
	return r ^ (r << 5)
}

func unit(r uint32) float32 { return float32(r>>8) / 16777216.0 } // in [0,1)

// floor with holes, platforms, pillars
func solidTile(c, r int) bool {
	return (r >= 16 && c%20 < 17) || (r == 11 && c%16 < 5) || (r >= 13 && c%32 == 30)
}

// left and right of the level is solid, above and below is air
func solid(tiles []uint8, x, y float32) bool {
	if x < 0.0 || x >= LW*T {
		return true
	}
	if y < 0.0 || y >= LH*T {
		return false
	}
	return tiles[int(uint32(y/T))*LW+int(uint32(x/T))] == 1
}

func tileLeft(v float32) float32 { return float32(math.Floor(float64(v/T))) * T }

func spawnBall(r uint32) Ent {
	r1 := rnd(r)
	r2 := rnd(r1)
	return Ent{unit(r) * (LW*T - BS), unit(r1) * 160.0, (unit(r2) - 0.5) * 240.0, 0.0, unit(rnd(r2)), 8}
}

func ball(tiles []uint8, e Ent, r uint32) Ent {
	vy := min(900.0, e.vy+900.0*DT)
	nx := e.x + e.vx*DT
	px := nx
	if e.vx > 0.0 {
		px = nx + BS
	}
	x, vx := nx, e.vx
	if solid(tiles, px, e.y+BS*0.5) {
		x, vx = e.x, -e.vx
	}
	ny := e.y + vy*DT
	switch {
	case ny > LH*T:
		n := spawnBall(r)
		n.t = e.t
		return n
	case vy > 0.0 && solid(tiles, x+BS*0.5, ny+BS):
		e.x, e.y, e.vx, e.vy = x, tileLeft(ny+BS)-BS, vx, -(250.0 + unit(r)*350.0)
	case vy < 0.0 && solid(tiles, x+BS*0.5, ny):
		e.x, e.vx, e.vy = x, vx, 0.0
	default:
		e.x, e.y, e.vx, e.vy = x, ny, vx, vy
	}
	return e
}

func fnv4(h uint64, v uint32) uint64 {
	const p = 1099511628211
	h = (h ^ uint64(v&255)) * p
	h = (h ^ uint64(v>>8&255)) * p
	h = (h ^ uint64(v>>16&255)) * p
	return (h ^ uint64(v>>24)) * p
}

func main() {
	k, steps := 1000, 100
	if len(os.Args) > 2 {
		k, _ = strconv.Atoi(os.Args[1])
		steps, _ = strconv.Atoi(os.Args[2])
	}
	tiles := make([]uint8, LW*LH)
	for i := range tiles {
		if solidTile(i%LW, i/LW) {
			tiles[i] = 1
		}
	}
	balls := make([]Ent, k)
	heat := make([]float32, k)
	rng := uint32(2463534242)
	drawn := uint64(14695981039346656037)
	var energy float32
	for s := 0; s < steps; s++ {
		for i := range balls { // stress: every ball steps; an empty slot gets a ball
			rng = rnd(rng)
			if balls[i].kind == 8 {
				balls[i] = ball(tiles, balls[i], rng)
			} else {
				balls[i] = spawnBall(rng)
			}
		}
		for i := range heat { // warm
			heat[i] = heat[i]*0.98 + float32(math.Abs(float64(balls[i].vy)))*DT
		}
		energy = 0.0
		for _, h := range heat {
			energy += h
		}
		for i := range balls { // render
			drawn = fnv4(fnv4(drawn, math.Float32bits(balls[i].x)), math.Float32bits(balls[i].y))
		}
	}
	fmt.Println(drawn, math.Float32bits(energy))
}
