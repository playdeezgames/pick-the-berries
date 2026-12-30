// The farm, the market and the road between them.
#+build js
package main

import "core:fmt"
import "core:math"
import "ptb:game"

EYE :: 1.5
BACK :: 0.7 // the camera stands this far behind the centre of the player's cell
YARD_PITCH :: 17.0
BOX_H :: 0.28
BED :: 0.55 // the top of the cart's bed

set_pitch :: proc(rad: f32) {cam.pc, cam.ps = math.cos(rad), math.sin(rad)}

// --- Things --------------------------------------------------------------------------------------

// A shallow box in the cell at (x, z) with its floor at y. Its cartons show only when nothing is on top.
draw_carton_box :: proc(x, z, y: f32, full, empties: int, rgb: u32, show: bool) {
	lo, hi := V3{x + 0.06, y, z + 0.06}, V3{x + 0.94, y + BOX_H - 0.02, z + 0.94}
	draw_box(lo, hi, rgb)
	if !show {return}
	for i in 0 ..< full + empties {
		cx := lo.x + 0.04 + f32(i % 6) * 0.135
		cz := lo.z + 0.04 + f32(i / 6) * 0.205
		q := [4]V3{{cx, hi.y, cz}, {cx + 0.12, hi.y, cz}, {cx + 0.12, hi.y, cz + 0.18}, {cx, hi.y, cz + 0.18}}
		if i < full {draw_poly(q[:], BERRY, 0.55, BERRY)} else {draw_poly(q[:], CARTON_LINE)}
	}
}

draw_bush :: proc(cx, cz: f32, units: f32, faced: bool) {
	rings := [4]Ring{ring_at(cx, 0, cz, 0.34), ring_at(cx, 0.3, cz, 0.47), ring_at(cx, 0.72, cz, 0.44), ring_at(cx, 1.0, cz, 0.24)}
	draw_tube(rings[:], HILITE if faced else BUSH_LINE)
	// Two units to a berry, on the sides that show.
	n := int(units / 2)
	for i in 0 ..< n {
		a := f32(i) * 2.39996
		y := 0.16 + f32((i * 5 + 2) % 18) / 18 * 0.78
		r := f32(0.44) if y < 0.7 else 0.44 - (y - 0.7) * 0.7
		out := V3{math.cos(a), 0, math.sin(a)}
		p := V3{cx, y, cz} + out * r
		view := cam.pos - p
		if view.x * out.x + view.z * out.z <= 0 {continue}
		draw_berry(p)
	}
}

draw_berry :: proc(p: V3) {
	c := to_cam(p)
	if c.z < 0.3 {return}
	x, y := project(c)
	r := clamp(0.045 * focal / c.z, 0.7, 6)
	pts := [12]f32{x - r, y, x - r / 2, y - r, x + r / 2, y - r, x + r, y, x + r / 2, y + r, x - r / 2, y + r}
	poly(&pts[0], 6, BERRY, 1, BERRY, false)
}

// The horse, its rump at o, facing f. stride moves its legs; nod drops its head.
draw_horse :: proc(o, f, r: V3, stride: f32, nod: f32) {
	Station :: struct {
		w, v:   f32, // along the horse and up
		ru, rn: f32, // half width, half depth
		nw, nv: f32, // which way the depth runs
	}
	ring :: proc(o, f, r: V3, s: Station) -> (out: Ring) {
		for i in 0 ..< SIDES {
			a := (f32(i) + 0.5) * 2 * math.PI / SIDES
			d := math.sin(a) * s.rn
			out[i] = o + r * (math.cos(a) * s.ru) + f * (s.w + s.nw * d) + V3{0, s.v + s.nv * d, 0}
		}
		return
	}
	Part :: struct {
		rings: [5]Ring,
		n:     int,
		dist:  f32,
	}
	parts: [7]Part
	bob := 0.03 * math.sin(stride * 4 * math.PI)
	body := [5]Station {
		{0, 1.14 + bob, 0.15, 0.17, 0, 1},
		{0.1, 1.14 + bob, 0.27, 0.29, 0, 1},
		{0.38, 1.14 + bob, 0.31, 0.34, 0, 1},
		{1.0, 1.12 + bob, 0.29, 0.33, 0, 1},
		{1.35, 1.2 + bob, 0.17, 0.24, 0, 1},
	}
	neck := [3]Station{{1.2, 1.3 + bob, 0.13, 0.24, -0.7, 0.7}, {1.5, 1.62 + bob - nod * 0.5, 0.1, 0.17, -0.7, 0.7}, {1.68, 1.86 + bob - nod, 0.08, 0.13, -0.7, 0.7}}
	head := [3]Station{{1.6, 1.94 + bob - nod, 0.09, 0.12, 0.5, 0.85}, {1.82, 1.82 + bob - nod, 0.09, 0.11, 0.5, 0.85}, {2.1, 1.6 + bob - nod, 0.055, 0.07, 0.5, 0.85}}
	for s, i in body {parts[0].rings[i] = ring(o, f, r, s)}
	for s, i in neck {parts[1].rings[i] = ring(o, f, r, s)}
	for s, i in head {parts[2].rings[i] = ring(o, f, r, s)}
	parts[0].n, parts[1].n, parts[2].n = 5, 3, 3
	for leg in 0 ..< 4 {
		hind, left := leg < 2, leg % 2 == 0
		phase := stride + (0 if hind == left else 0.5) // a trot's diagonal pairs
		swing := 0.22 * math.sin(phase * 2 * math.PI)
		lift := 0.12 * max(math.cos(phase * 2 * math.PI), 0)
		if stride == 0 {swing, lift = 0, 0}
		w: f32 = 0.18 if hind else 1.15
		u: f32 = -0.17 if left else 0.17
		p := &parts[3 + leg]
		p.rings[0] = ring(o + r * u, f, r, {w, 1.0 + bob, 0.08, 0.14 if hind else 0.12, 1, 0})
		p.rings[1] = ring(o + r * u, f, r, {w + swing * 0.5 + 0.02, 0.5, 0.05, 0.06, 1, 0})
		p.rings[2] = ring(o + r * u, f, r, {w + swing, lift, 0.06, 0.07, 1, 0})
		p.n = 3
	}
	for &p in parts {
		mid := (p.rings[0][0] + p.rings[0][4] + p.rings[p.n - 1][0] + p.rings[p.n - 1][4]) / 4 - cam.pos
		p.dist = mid.x * mid.x + mid.y * mid.y + mid.z * mid.z
	}
	far_first :: proc(ps: []Part) {
		for i in 1 ..< len(ps) {
			for j := i; j > 0 && ps[j - 1].dist < ps[j].dist; j -= 1 {ps[j - 1], ps[j] = ps[j], ps[j - 1]}
		}
	}
	at :: proc(o, f, r: V3, u, v, w: f32) -> V3 {return o + r * u + f * w + V3{0, v, 0}}
	draw_tail :: proc(o, f, r: V3, bob, stride: f32, ring: proc(o, f, r: V3, s: Station) -> Ring) {
		sway := 0.06 * math.sin(stride * 2 * math.PI)
		tail := [4]Ring {
			ring(o, f, r, {0.0, 1.3 + bob, 0.025, 0.025, 1, 0}),
			ring(o + r * (sway * 0.3), f, r, {-0.09, 1.14 + bob, 0.05, 0.04, 1, 0}),
			ring(o + r * (sway * 0.7), f, r, {-0.11, 0.85, 0.055, 0.045, 1, 0}),
			ring(o + r * sway, f, r, {-0.08, 0.55, 0.015, 0.015, 1, 0}),
		}
		draw_tube(tail[:], HORSE_LINE)
	}
	behind := cam.pos - o
	from_behind := behind.x * f.x + behind.z * f.z < 0.1
	// The legs go first: their tops are inside the body, which the eye is always above, so the body covers them.
	legs, rest := parts[3:], parts[:3]
	far_first(legs)
	far_first(rest)
	if !from_behind {draw_tail(o, f, r, bob, stride, ring)}
	for &p in legs {draw_tube(p.rings[:p.n], HORSE_LINE)}
	for &p in rest {draw_tube(p.rings[:p.n], HORSE_LINE)}
	for u in ([2]f32{-0.06, 0.06}) {
		e := [3]V3{at(o, f, r, u - 0.03, 2.02 + bob - nod, 1.6), at(o, f, r, u + 0.03, 2.02 + bob - nod, 1.6), at(o, f, r, u * 1.3, 2.18 + bob - nod, 1.6)}
		draw_poly(e[:], HORSE_LINE)
	}
	if from_behind {draw_tail(o, f, r, bob, stride, ring)}
}

// Someone at the counter's far side.
draw_customer :: proc(x, z: f32, seed: int) {
	h := 0.92 + f32(seed * 37 % 7) * 0.035
	body := [4]Ring{ring_at(x, 0, z, 0.26), ring_at(x, 0.7 * h, z, 0.2), ring_at(x, 1.3 * h, z, 0.24), ring_at(x, 1.42 * h, z, 0.08)}
	draw_tube(body[:], PERSON_LINE)
	head := [4]Ring{ring_at(x, 1.42 * h, z, 0.07), ring_at(x, 1.52 * h, z, 0.13), ring_at(x, 1.65 * h, z, 0.13), ring_at(x, 1.74 * h, z, 0.05)}
	draw_tube(head[:], PERSON_LINE)
	if seed % 3 == 0 {
		hat := [2]Ring{ring_at(x, 1.66 * h, z, 0.24), ring_at(x, 1.69 * h, z, 0.24)}
		draw_tube(hat[:], PERSON_LINE)
	}
}

// --- The farm and the market ---------------------------------------------------------------------

Item_Kind :: enum u8 {
	Cell,
	Wheel,
	Horse,
	Customer,
}

Item :: struct {
	kind: Item_Kind,
	x, z: int,
	p:    V3,
	dist: f32,
}

items: [260]Item
n_items: int

add_item :: proc(kind: Item_Kind, x, z: int, p: V3) {
	d := p - cam.pos
	if d.x * cam.f.x + d.z * cam.f.z < -1.2 || n_items >= len(items) {return} // behind the camera
	items[n_items] = {kind, x, z, p, d.x * d.x + d.z * d.z}
	n_items += 1
}

draw_yard_scene :: proc() {
	g := &state
	f := dir_v(g.facing)
	cam = {
		pos  = V3{f32(g.px) + 0.5, EYE, f32(g.pz) + 0.5} - f * BACK,
		f    = f,
		r    = dir_v(game.turn(g.facing, 1)),
		near = 0.05,
	}
	set_pitch(YARD_PITCH * math.PI / 180)
	w, d := game.size(g)
	z0 := game.COUNTER_Z + 1 if g.place == .Market else 0
	draw_hills(math.atan2(f.x, -f.z))
	if g.place == .Farm {draw_barn({4, 0, -9})} else {draw_market_row()}
	for x in 0 ..= w {draw_line({f32(x), 0, f32(z0)}, {f32(x), 0, f32(d)}, FLOOR_LINE)}
	for z in z0 ..= d {draw_line({0, 0, f32(z)}, {f32(w), 0, f32(z)}, FLOOR_LINE)}
	draw_fence({0, 0, f32(z0)}, {0, 0, f32(d)}, d - z0)
	draw_fence({f32(w), 0, f32(z0)}, {f32(w), 0, f32(d)}, d - z0)
	draw_fence({0, 0, f32(d)}, {f32(w), 0, f32(d)}, w)
	if g.place == .Farm {
		draw_fence({0, 0, 0}, {f32(w), 0, 0}, w)
	} else {
		draw_fence({0, 0, f32(z0)}, {f32(game.COUNTER_X0), 0, f32(z0)}, game.COUNTER_X0)
		draw_fence({f32(game.COUNTER_X1), 0, f32(z0)}, {f32(w), 0, f32(z0)}, w - game.COUNTER_X1)
	}

	n_items = 0
	for z in 0 ..< d {
		for x in 0 ..< w {
			#partial switch game.thing(g, x, z) {
			case .Outside, .Street, .Horse:
				continue
			case .Floor:
				fx, fz := game.faced(g)
				if game.box_at(g, x, z) == nil && !(g.hands == .Box && fx == x && fz == z) {continue}
			}
			add_item(.Cell, x, z, {f32(x) + 0.5, 0, f32(z) + 0.5})
		}
	}
	cz := f32(game.cart_z(g))
	back := f32(game.CART_X1 - game.rows(g))
	for side in ([2]f32{cz - 0.04, cz + 3.04}) {
		add_item(.Wheel, 0, 0, {f32(game.CART_X1) - 0.55, 0, side})
		if game.rows(g) > 1 {add_item(.Wheel, 0, 0, {back + 0.55, 0, side})}
	}
	add_item(.Horse, 0, 0, {f32(game.CART_X1) + 1.2, 0, cz + 1.5})
	if g.place == .Market {
		for i in 0 ..< int(g.queue) {
			x := f32(game.CUSTOMER_X) + 0.5 + f32(i) * 0.9
			if g.order == 0 {x += 0.9 * (1 - min(g.step_t / game.STEP_UP_SECONDS, 1))}
			add_item(.Customer, i, 0, {x, 0, 1.4 - f32(i % 2) * 0.25})
		}
	}
	for i in 1 ..< n_items { 	// far to near
		it := items[i]
		j := i - 1
		for j >= 0 && items[j].dist < it.dist {
			items[j + 1] = items[j]
			j -= 1
		}
		items[j + 1] = it
	}
	for it in items[:n_items] {
		switch it.kind {
		case .Cell:
			draw_cell(it.x, it.z)
		case .Wheel:
			draw_wheel(it.p)
		case .Horse:
			draw_horse({f32(game.CART_X1) + 0.25, 0, cz + 1.5}, {1, 0, 0}, {0, 0, 1}, 0, 0.12 + 0.1 * math.sin(f32(math.mod(g.played, 1000)) * 0.7))
		case .Customer:
			draw_customer(it.p.x, it.p.z, int(g.served % 1000) + it.x)
		}
	}
}

draw_fence :: proc(a, b: V3, posts: int) {
	up := V3{0, 1, 0}
	draw_line(a + up * 0.45, b + up * 0.45, FENCE_LINE)
	draw_line(a + up * 0.85, b + up * 0.85, FENCE_LINE)
	for i in 0 ..= posts {
		p := a + (b - a) * (f32(i) / f32(posts))
		draw_line(p, p + up, FENCE_LINE)
	}
}

draw_barn :: proc(o: V3) {
	if cam.f.z > 0.5 {return}
	draw_box(o, o + {6, 3, 4}, FENCE_LINE)
	gable := [3]V3{o + {0, 3, 4}, o + {6, 3, 4}, o + {3, 5, 4}}
	draw_poly(gable[:], FENCE_LINE)
	door := [4]V3{o + {2, 0, 4}, o + {4, 0, 4}, o + {4, 2.3, 4}, o + {2, 2.3, 4}}
	draw_poly(door[:], FENCE_LINE)
	draw_line(o + {2, 0, 4}, o + {4, 2.3, 4}, FENCE_LINE)
	draw_line(o + {4, 0, 4}, o + {2, 2.3, 4}, FENCE_LINE)
}

// Other people's stalls, across the street.
draw_market_row :: proc() {
	if cam.f.z > 0.5 {return}
	for i in 0 ..< 5 {
		x := -4 + f32(i) * 4
		draw_box({x, 0, -5}, {x + 3, 0.9, -4.2}, FENCE_LINE)
		for u in ([2]f32{0.1, 2.9}) {draw_line({x + u, 0.9, -4.3}, {x + u, 2.1, -4.3}, FENCE_LINE)}
		awning := [4]V3{{x - 0.1, 2.1, -3.9}, {x + 3.1, 2.1, -3.9}, {x + 3.1, 2.7, -5}, {x - 0.1, 2.7, -5}}
		draw_poly(awning[:], FENCE_LINE)
		for k in 1 ..< 6 {
			u := f32(k) / 6
			draw_line(awning[0] + (awning[1] - awning[0]) * u, awning[3] + (awning[2] - awning[3]) * u, FLOOR_LINE)
		}
	}
}

draw_wheel :: proc(p: V3) {
	R :: 0.45
	pts: [8]V3
	for i in 0 ..< 8 {
		a := (f32(i) + 0.5) * math.PI / 4
		pts[i] = {p.x + math.cos(a) * R, R + math.sin(a) * R, p.z}
	}
	draw_poly(pts[:], CART_LINE)
	for i in 0 ..< 4 {draw_line(pts[i], pts[i + 4], CART_LINE)}
}

draw_cell :: proc(x, z: int) {
	g := &state
	fx, fz := game.faced(g)
	faced := g.screen == .Play && fx == x && fz == z
	X, Z := f32(x), f32(z)
	switch game.thing(g, x, z) {
	case .Bush:
		draw_bush(X + 0.5, Z + 0.5, g.bushes[game.bush_index(x, z)], faced)
	case .Bare:
		r := ring_at(X + 0.5, 0, Z + 0.5, 0.3)
		draw_poly(r[:], FLOOR_LINE)
	case .Supplies:
		n := min((int(g.supplies) + 2) / 3, 4)
		for i in 0 ..< n {draw_carton_box(X, Z, f32(i) * BOX_H, 0, game.CARTONS_PER_BOX, HILITE if faced else BOX_LINE, i == n - 1)}
		label({X + 0.5, 1.45, Z + 0.5}, "BOXES", BOX_LINE, 9)
	case .Pile:
		n := min(int(g.packed), 4)
		for i in 0 ..< n {draw_carton_box(X, Z, f32(i) * BOX_H, game.CARTONS_PER_BOX, 0, HILITE if faced else BOX_LINE, i == n - 1)}
		if n == 0 {
			q := [4]V3{{X + 0.06, 0, Z + 0.06}, {X + 0.94, 0, Z + 0.06}, {X + 0.94, 0, Z + 0.94}, {X + 0.06, 0, Z + 0.94}}
			draw_poly(q[:], BOX_LINE, 0, BG, true)
		}
		label({X + 0.5, 1.45, Z + 0.5}, "PACKED", BOX_LINE, 9)
	case .Board:
		draw_line({X + 0.4, 0, Z + 0.15}, {X + 0.4, 0.6, Z + 0.15}, CART_LINE)
		draw_line({X + 0.4, 0, Z + 0.85}, {X + 0.4, 0.6, Z + 0.85}, CART_LINE)
		draw_box({X + 0.35, 0.6, Z + 0.05}, {X + 0.45, 1.35, Z + 0.95}, HILITE if faced else CART_LINE)
		label({X + 0.45, 0.98, Z + 0.5}, "SHOP", CART_LINE, 9)
	case .Cart:
		draw_box({X, BED - 0.15, Z}, {X + 1, BED, Z + 1}, CART_LINE)
		// Stacks fill from the horse's end, three across.
		slot := (game.CART_X1 - 1 - x) * game.STACKS_PER_ROW + (z - game.cart_z(g))
		n := clamp(int(g.cart) - slot * game.STACK, 0, game.STACK)
		for i in 0 ..< n {draw_carton_box(X, Z, BED + f32(i) * BOX_H, game.CARTONS_PER_BOX, 0, HILITE if faced && i == n - 1 else BOX_LINE, i == n - 1)}
	case .Counter:
		draw_box({X, 0, Z + 0.15}, {X + 1, 0.9, Z + 0.85}, CART_LINE)
	case .Table:
		draw_box({X, 0, Z}, {X + 1, 0.5, Z + 1}, CART_LINE)
		boxes := (int(g.stall) + game.CARTONS_PER_BOX - 1) / game.CARTONS_PER_BOX
		slot := x - 6
		n := (boxes + 2 - slot) / 3
		for i in 0 ..< n {
			full := game.CARTONS_PER_BOX
			if part := int(g.stall) % game.CARTONS_PER_BOX; part > 0 && i * 3 + slot == boxes - 1 {full = part}
			draw_carton_box(X, Z, 0.5 + f32(i) * BOX_H * 0.8, full, 0, HILITE if faced else BOX_LINE, i == n - 1)
		}
	case .Floor:
		if b := game.box_at(g, x, z); b != nil {
			draw_carton_box(X, Z, 0, int(b.full), int(b.empties), HILITE if faced else BOX_LINE, true)
		} else if faced && g.place == .Farm && !game.cart_ground(g, x, z) {
			draw_box({X + 0.06, 0, Z + 0.06}, {X + 0.94, BOX_H, Z + 0.94}, BOX_LINE, 0, true)
		}
	case .Outside, .Horse, .Street:
	}
}

// What is in the player's arms, low in the view.
draw_held :: proc() {
	g := &state
	carton :: proc(x, y, z: f32, fill: f32) {
		c := box_corners({x - 0.09, y, z}, {x + 0.09, y + 0.1, z + 0.16})
		draw_cam_box(c, CARTON_LINE)
		n := int(fill * 6 + 0.01)
		for i in 0 ..< n {
			px, py := project({x - 0.055 + f32(i % 3) * 0.055, y + 0.11, z + 0.04 + f32(i / 3) * 0.08})
			r: f32 = 5
			pts := [12]f32{px - r, py, px - r / 2, py - r, px + r / 2, py - r, px + r, py, px + r / 2, py + r, px - r / 2, py + r}
			poly(&pts[0], 6, BERRY, 1, BG, false)
		}
	}
	switch g.hands {
	case .Empty:
	case .Carton:
		carton(0.1, -0.33, 0.72, f32(g.units) / game.CARTON_UNITS)
	case .Armful:
		for i in 0 ..< int(g.held) {carton(-0.25 + f32(i % 3) * 0.2, -0.40 + f32(i / 3) * 0.12, 0.85, 1)}
	case .Box:
		c := box_corners({-0.42, -0.62, 0.85}, {0.42, -0.45, 1.35})
		draw_cam_box(c, BOX_LINE)
		b := g.held_box
		for i in 0 ..< int(b.full + b.empties) {
			x := -0.39 + f32(i % 6) * 0.132
			z := 1.31 - f32(i / 6) * 0.115
			q := [4]V3{{x, -0.45, z}, {x + 0.118, -0.45, z}, {x + 0.118, -0.45, z - 0.1}, {x, -0.45, z - 0.1}}
			if i < int(b.full) {draw_cam_poly(q[:], BERRY, 0.55, BERRY)} else {draw_cam_poly(q[:], BG, 1, CARTON_LINE)}
		}
	}
}

// Distant hills and stars, fixed to the compass (after Drive the Truck).
draw_hills :: proc(heading: f32) {
	horizon_at :: proc(elev: f32) -> f32 {
		return HORIZON - math.tan(elev + math.atan2(cam.ps, cam.pc)) * focal
	}
	for i in 0 ..< 60 {
		a := f32(i) * 2.39996 + 0.7 - heading
		a -= math.floor((a + math.PI) / (2 * math.PI)) * 2 * math.PI
		if abs(a) > 0.7 {continue}
		x := W / 2 + math.tan(a) * focal
		y := horizon_at(0.06 + f32((i * 53) % 23) * 0.022)
		line(x, y, x + 0.6, y, 0x3a6a4a)
	}
	px, py: f32
	for sx := f32(-4); sx <= W + 4; sx += 4 {
		a := math.atan((sx - W / 2) / focal) + heading
		el := (2.2 + 1.4 * math.sin(3 * a) + 0.9 * math.sin(7 * a + 1) + 0.4 * math.sin(17 * a + 2)) * math.PI / 180
		y := horizon_at(el)
		if sx > -4 {line(px, py, sx, y, 0x1f5a36)}
		px, py = sx, y
	}
}

// --- The road ------------------------------------------------------------------------------------
// A country lane. s runs along the drive; the way home is the same road the other way round.

SAMPLE :: 2.5
VIEW :: 240.0
N_SAMPLES :: int(VIEW / SAMPLE) + 2
GROUND :: 45.0
LANE :: 2.0 // half the lane's width
SEAT :: 2.35 // eye height on the cart's seat

Sample :: struct {
	x, z, y, h: f32,
	s:          f64,
}
road: [N_SAMPLES]Sample
n_road: int

CURVES := [3][3]f64{{0.0030, 210, 0.3}, {0.0022, 95, 1.9}, {0.0012, 520, 4.0}} // curvature (1/m), length (m), phase
HILLS := [3][3]f64{{7, 260, 0.0}, {2.5, 90, 1.1}, {0.5, 37, 2.3}} // height (m), length (m), phase

// Metres from the farm.
from_farm :: proc(s: f64) -> f64 {return s if state.place == .To_Market else game.ROAD - s}

heading :: proc(s: f64) -> f64 {
	h: f64
	for c in CURVES {h += c[0] * c[1] * math.sin(from_farm(s) / c[1] + c[2])}
	return h
}

elevation :: proc(s: f64) -> f64 {
	y: f64
	for c in HILLS {y += c[0] * math.sin(from_farm(s) / c[1] + c[2])}
	return y
}

build_road :: proc() {
	s_cam := state.dist
	h_cam := heading(s_cam)
	s := math.floor(s_cam / SAMPLE) * SAMPLE
	back := s_cam - s
	x, z := 0.0, -back
	n_road = 0
	for n_road < N_SAMPLES {
		road[n_road] = {f32(x), f32(z), f32(elevation(s)), f32(heading(s) - h_cam), s}
		n_road += 1
		if s >= min(s_cam + VIEW, game.ROAD + 60) {break}
		h := heading(s + SAMPLE / 2) - h_cam
		x += math.sin(h) * SAMPLE
		z += math.cos(h) * SAMPLE
		s += SAMPLE
	}
	grade := (elevation(s_cam + 1) - elevation(s_cam - 1)) / 2
	cam = {
		pos  = {0, f32(elevation(s_cam)) + SEAT, 0},
		f    = {0, 0, 1},
		r    = {1, 0, 0},
		near = 0.4,
	}
	set_pitch(10 * math.PI / 180 - f32(math.atan(grade)))
}

// A point u metres right of the lane's middle and v up, at road sample k.
at :: proc(k: int, u, v: f32) -> V3 {
	r := road[k]
	return {r.x + math.cos(r.h) * u, r.y + v, r.z - math.sin(r.h) * u}
}

draw_road_box :: proc(k0, k1: int, u0, u1, v0, v1: f32, rgb: u32) {
	c: [8]V3
	for i in 0 ..< 8 {
		c[i] = to_cam(at(k0 if i & 4 == 0 else k1, u0 if i & 1 == 0 else u1, v0 if i & 2 == 0 else v1))
	}
	draw_cam_box(c, rgb)
}

draw_tree :: proc(p: V3, size: f32) {
	draw_line(p, p + {0, 1.2 * size, 0}, HORSE_LINE)
	c := to_cam(p)
	if c.z > 110 { 	// far off, an outline will do
		t := [3]V3{p + {-1.1 * size, 1.2 * size, 0}, p + {1.1 * size, 1.2 * size, 0}, p + {0, 4 * size, 0}}
		draw_poly(t[:], FENCE_LINE)
		return
	}
	rings := [4]Ring{ring_at(p.x, p.y + 1.1 * size, p.z, 0.7 * size), ring_at(p.x, p.y + 1.9 * size, p.z, 1.3 * size), ring_at(p.x, p.y + 3.1 * size, p.z, 1.0 * size), ring_at(p.x, p.y + 3.8 * size, p.z, 0.35 * size)}
	draw_tube(rings[:], FENCE_LINE)
}

draw_strip :: proc(k: int) {
	s0, s1 := road[k].s, road[k + 1].s
	q := [4]V3{at(k, -GROUND, 0), at(k, GROUND, 0), at(k + 1, GROUND, 0), at(k + 1, -GROUND, 0)}
	draw_poly(q[:], BG) // hides whatever is beyond a crest
	home := state.place == .To_Farm
	side: f32 = -1 if home else 1 // things on the right going out are on the left coming back
	for u in ([2]f32{-LANE, LANE}) {draw_line(at(k, u, 0), at(k + 1, u, 0), FENCE_LINE)}
	// Ruts, a strip of grass between them, and grass at the edges.
	for u in ([2]f32{-0.7, 0.7}) {draw_line(at(k, u, 0), at(k + 1, u, 0), FLOOR_LINE)}
	for u in ([4]f32{-30, -14, 14, 30}) {draw_line(at(k, u, 0), at(k + 1, u, 0), 0x163d26)}
	// Everything beside the lane belongs to a stretch of it, counted from the farm.
	n := int(math.floor(min(from_farm(s0), from_farm(s1)) / SAMPLE + 0.5))
	hash := (n * 7919 + 13) % 101
	if hash < 0 {hash += 101}
	if n % 2 == 0 {
		h := f32(0.15 + 0.01 * f32(hash % 17))
		for u in ([2]f32{-LANE - 0.5, LANE + 0.4}) {
			draw_line(at(k, u * side, 0), at(k, u * side - 0.08, h), BUSH_LINE)
			draw_line(at(k, u * side, 0), at(k, u * side + 0.1, h * 0.8), BUSH_LINE)
		}
	}
	// A fence along some of the fields.
	for u, i in ([2]f32{-4.5, 4.5}) {
		if (n / 40 + i * 3) % 5 >= 3 {continue}
		draw_line(at(k, u * side, 0.8), at(k + 1, u * side, 0.8), 0x2f7a4c)
		draw_line(at(k, u * side, 0.45), at(k + 1, u * side, 0.45), 0x2f7a4c)
		draw_line(at(k, u * side, 0), at(k, u * side, 1), 0x2f7a4c)
	}
	if hash < 9 {
		u := f32(7 + hash * 2) * (1 if n % 2 == 0 else -1) * side
		draw_tree(at(k, u, 0), 0.8 + f32(hash % 4) * 0.2)
	}
	// A milestone each mile, counted down, and a sign near the end.
	left0, left1 := game.ROAD - s0, game.ROAD - s1
	mile := math.floor(left0 / game.MILE)
	if mile >= 1 && left1 < mile * game.MILE {
		draw_road_box(k, min(k + 1, n_road - 1), 3, 3.8, 0, 1, CART_LINE)
		buf: [32]u8
		label(at(k, 3.4, 1.5), fmt.bprintf(buf[:], "%s %d MI", "HOME" if home else "MARKET", int(mile)), CART_LINE, 60)
	}
}

// The far end: a gate over the lane, and what lies beyond it.
draw_gate :: proc(k: int) {
	last := n_road - 1
	k1, k2 := min(k + 5, last), min(k + 9, last)
	if state.place == .To_Farm {
		if k2 > k1 {draw_road_box(k1, k2, 4, 12, 0, 5, FENCE_LINE)}
	} else {
		for i := 3; i >= 0; i -= 1 {
			a, b := min(k + 3 + i * 3, last), min(k + 4 + i * 3, last)
			if b == a {continue}
			for u in ([2]f32{-7, 4}) {
				draw_road_box(a, b, u, u + 3, 0, 0.9, FENCE_LINE)
				draw_road_box(a, b, u - 0.2, u + 3.2, 2.1, 2.5, FENCE_LINE)
			}
		}
	}
	for u in ([2]f32{-3, 3}) {draw_line(at(k, u, 0), at(k, u, 3.4), CART_LINE)}
	sign := [4]V3{at(k, -3, 3.4), at(k, 3, 3.4), at(k, 3, 4.3), at(k, -3, 4.3)}
	draw_poly(sign[:], CART_LINE)
	label(at(k, 0, 3.85), "HOME" if state.place == .To_Farm else "MARKET", CART_LINE, 45)
}

draw_road_scene :: proc() {
	g := &state
	build_road()
	compass := f32(heading(g.dist))
	if g.place == .To_Farm {compass += math.PI}
	draw_hills(compass)
	for k := n_road - 2; k >= 0; k -= 1 {
		draw_strip(k)
		gate := game.ROAD + 5
		if gate >= road[k].s && gate < road[k + 1].s {draw_gate(k)}
	}
	// The horse in its shafts, seen from the seat.
	ground := cam.pos.y - SEAT
	o := V3{0, ground, 2.3}
	for u in ([2]f32{-0.45, 0.45}) {draw_line({u, ground + 0.75, 1.0}, {u, ground + 1.0, 3.6}, CART_LINE)}
	draw_horse(o, {0, 0, 1}, {1, 0, 0}, g.stride if g.speed > 0.05 else 0, 0.06 * math.sin(g.stride * 2 * math.PI))
	for u in ([2]f32{-0.1, 0.1}) {draw_line({u * 1.5, ground + 1.55, 0.6}, {u, ground + 1.72, 4.0}, HORSE_LINE)} // the reins
	board := [8]f32{40, H + 2, 62, H - 30, W - 62, H - 30, W - 40, H + 2}
	poly(&board[0], 4, BG, 1, CART_LINE, false)
}

PACES := [3]string{"STANDING", "WALK", "TROT"}

draw_road_hud :: proc() {
	g := &state
	buf: [64]u8
	text(104, H - 18, PACES[g.pace], TEXT, 1, true)
	text(104, H - 7, fmt.bprintf(buf[:], "%.0f MPH", g.speed / game.MPH), DIM, 1, true)
	text(216, H - 18, fmt.bprintf(buf[:], "%.1f MI", game.remaining(g) / game.MILE), TEXT, 1, true)
	text(216, H - 7, "TO MARKET" if g.place == .To_Market else "TO HOME", DIM, 1, true)
	if g.pace == 0 && g.speed == 0 && g.message == "" {text(W / 2, 40, "W or Up: walk, then trot   S or Down: slower", HILITE, 1, true)}
	if g.message != "" {text(W / 2, 40, g.message, HILITE, 1, true)}
}
