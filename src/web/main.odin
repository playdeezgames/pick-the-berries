// Browser layer: wireframe drawing, sounds, saving and input routing. Rules and state live in package game.
// This file holds the frame, the 3D helpers and the text; scenes.odin draws the farm, the market and the road.
#+build js
package main

import "base:runtime"
import "core:fmt"
import "core:math"
import "core:time"
import "ptb:game"

foreign import canvas "canvas"
@(default_calling_convention = "contextless")
foreign canvas {
	// rgb is 0xRRGGBB; coordinates are logical pixels, y down.
	clear_screen :: proc(rgb: u32) ---
	// A filled polygon of n points (x, y pairs), outlined. fill_alpha 0 leaves it hollow.
	poly :: proc(pts: [^]f32, n: i32, fill: u32, fill_alpha: f32, line: u32, dashed: bool) ---
	line :: proc(x1, y1, x2, y2: f32, rgb: u32) ---
	play_sound :: proc(sound: i32) ---
	// Bitmap text (m5x7). y is the baseline; x is the centre when centered.
	draw_text :: proc(x, y: f32, text: string, rgb: u32, scale: i32, centered: bool) ---
	save_state :: proc(ptr: rawptr, n: i32) ---
	load_state :: proc(ptr: rawptr, n: i32) -> i32 ---
}

W :: 320
H :: 200
HORIZON :: 100
FOV_DEG :: 70

BG :: 0x050a07
FLOOR_LINE :: 0x1c4a2e
FENCE_LINE :: 0x3fa866
BUSH_LINE :: 0x55c46a
BERRY :: 0xff4f64
CART_LINE :: 0x5ac8fa
BOX_LINE :: 0xf2c14e
CARTON_LINE :: 0xb8935a
HORSE_LINE :: 0xd9905a
PERSON_LINE :: 0xd98cf0
HILITE :: 0xffffff
TEXT :: 0xd8f5dc
DIM :: 0x6f9a7a

V3 :: [3]f32

Cam :: struct {
	pos:      V3,
	f, r:     V3,
	pc, ps:   f32, // the pitch's cosine and sine, looking down
	near:     f32,
}

ctx: runtime.Context
state: game.Game
cam: Cam
focal: f32

now :: proc() -> f64 {return f64(time.now()._nsec) / 1e9}

main :: proc() {
	ctx = context
	focal = (W / 2) / math.tan(f32(FOV_DEG) * math.PI / 360)
	state = game.new_game(u32(time.now()._nsec / 1000))
	bytes: [size_of(game.Save)]u8
	n := load_state(&bytes[0], i32(len(bytes)))
	if n > 0 {game.restore(&state, bytes[:n], now())}
}

save_now :: proc() {
	state.save_due = false
	state.saved_at = now()
	save_state(&state.save, size_of(game.Save))
}

@(export)
press :: proc "c" (cmd: i32) {
	context = ctx
	if cmd < 0 || cmd > i32(max(game.Command)) {return}
	game.press(&state, game.Command(cmd))
}

// A tap or click at logical (x, y). In the shop it marks a line, or buys the marked one; a tap off the
// list closes it. Elsewhere the page maps it to a command.
@(export)
tap :: proc "c" (x, y: f32) -> b32 {
	context = ctx
	if state.screen == .Title {
		game.press(&state, .Action)
		return true
	}
	if state.screen != .Shop {return false}
	l := int(math.floor((y - SHOP_Y + 9) / SHOP_STEP))
	if y < SHOP_Y - 9 || l >= game.SHOP_LINES {
		game.press(&state, .Close)
	} else if l == state.line {
		game.press(&state, .Action)
	} else {
		state.line = l
	}
	return true
}

@(export)
on_road :: proc "c" () -> b32 {
	context = ctx
	return b32(state.screen == .Play && game.on_road(&state))
}

// The page calls this when it is hidden or closed.
@(export)
flush :: proc "c" () {
	context = ctx
	if state.screen != .Title {save_now()}
}

// The page wipes the save, then calls this.
@(export)
start_over :: proc "c" () {
	context = ctx
	state = game.new_game(u32(time.now()._nsec / 1000))
}

// QA: advance the game by secs in 60 Hz frames and draw, for a browser that is not running frames.
@(export)
qa_advance :: proc "c" (secs: f32) {
	context = ctx
	for _ in 0 ..< int(secs * 60) {game.update(&state, 1.0 / 60)}
	draw()
	free_all(context.temp_allocator)
}

// QA: 0 a full cart at the farm, 1 on the road with metres left, 2 the market with a full cart,
// 3 every upgrade, 4 money, 5 the road home. Nothing is saved until the game next saves.
@(export)
qa_set :: proc "c" (what: i32, n: f64) {
	context = ctx
	g := &state
	g.screen = .Play
	switch what {
	case 0:
		g.cart = game.cart_cap(g)
	case 1, 5:
		g.place = .To_Market if what == 1 else .To_Farm
		g.dist = game.ROAD - n
	case 2:
		g.dist = game.ROAD
		g.cart = game.cart_cap(g)
		g.place = .To_Market
		game.arrive(g)
	case 3:
		for u in game.Upgrade {g.levels[int(u)] = u8(game.max_level(u))}
		for &b in g.bushes {b = game.BUSH_UNITS}
	case 4:
		g.money = i32(n)
	}
	draw()
}

@(export)
step :: proc(dt: f64, c: runtime.Context) -> bool {
	context = ctx
	// A hidden tab gets no frames; its time comes back in one piece and counts as being away.
	if dt > 1.5 {game.away(&state, dt)} else {game.update(&state, f32(min(dt, 0.1)))}
	for s in game.take_sounds(&state) {play_sound(i32(s))}
	if state.save_due && state.screen != .Title {save_now()}
	draw()
	free_all(context.temp_allocator)
	return true
}

// --- Projection and shapes -----------------------------------------------------------------------

dir_v :: proc(d: game.Dir) -> V3 {
	return {f32(game.DIR_DX[d]), 0, f32(game.DIR_DZ[d])}
}

to_cam :: proc(p: V3) -> V3 {
	d := p - cam.pos
	y, z := d.y, d.x * cam.f.x + d.z * cam.f.z
	return {d.x * cam.r.x + d.z * cam.r.z, y * cam.pc + z * cam.ps, z * cam.pc - y * cam.ps}
}

project :: proc(c: V3) -> (x, y: f32) {
	return W / 2 + c.x / c.z * focal, HORIZON - c.y / c.z * focal
}

// Clips a camera-space polygon to the near plane and draws it.
draw_cam_poly :: proc(pts: []V3, fill: u32, fill_alpha: f32, rgb: u32, dashed := false) {
	clipped: [16]V3
	n := 0
	for a, i in pts {
		b := pts[(i + 1) % len(pts)]
		a_in, b_in := a.z >= cam.near, b.z >= cam.near
		if a_in {
			clipped[n] = a
			n += 1
		}
		if a_in != b_in {
			clipped[n] = a + (b - a) * ((cam.near - a.z) / (b.z - a.z))
			n += 1
		}
	}
	if n < 3 {return}
	flat: [32]f32
	left, right := true, true
	for i in 0 ..< n {
		flat[i * 2], flat[i * 2 + 1] = project(clipped[i])
		if flat[i * 2] > -2 {left = false}
		if flat[i * 2] < W + 2 {right = false}
	}
	if left || right {return}
	poly(&flat[0], i32(n), fill, fill_alpha, rgb, dashed)
}

draw_poly :: proc(pts: []V3, rgb: u32, fill_alpha: f32 = 1, fill: u32 = BG, dashed := false) {
	c: [12]V3
	for p, i in pts {c[i] = to_cam(p)}
	draw_cam_poly(c[:len(pts)], fill, fill_alpha, rgb, dashed)
}

draw_line :: proc(a, b: V3, rgb: u32) {
	ca, cb := to_cam(a), to_cam(b)
	if ca.z < cam.near && cb.z < cam.near {return}
	if ca.z < cam.near {ca = ca + (cb - ca) * ((cam.near - ca.z) / (cb.z - ca.z))}
	if cb.z < cam.near {cb = cb + (ca - cb) * ((cam.near - cb.z) / (ca.z - cb.z))}
	x1, y1 := project(ca)
	x2, y2 := project(cb)
	line(x1, y1, x2, y2, rgb)
}

BOX_FACES := [6][4]int{{0, 2, 6, 4}, {1, 3, 7, 5}, {0, 1, 5, 4}, {2, 3, 7, 6}, {0, 1, 3, 2}, {4, 5, 7, 6}}

// Corners in camera space: bit 0 of the index is the high x, bit 1 the high y, bit 2 the high z.
draw_cam_box :: proc(corners: [8]V3, rgb: u32, fill_alpha: f32 = 1, dashed := false) {
	centre: V3
	for c in corners {centre += c}
	centre /= 8
	for face in BOX_FACES {
		q := [4]V3{corners[face[0]], corners[face[1]], corners[face[2]], corners[face[3]]}
		fc := (q[0] + q[1] + q[2] + q[3]) / 4
		n := fc - centre
		if n.x * fc.x + n.y * fc.y + n.z * fc.z >= 0 {continue} // facing away
		draw_cam_poly(q[:], BG, fill_alpha, rgb, dashed)
	}
}

box_corners :: proc(lo, hi: V3) -> (c: [8]V3) {
	for i in 0 ..< 8 {
		c[i] = {lo.x if i & 1 == 0 else hi.x, lo.y if i & 2 == 0 else hi.y, lo.z if i & 4 == 0 else hi.z}
	}
	return
}

draw_box :: proc(lo, hi: V3, rgb: u32, fill_alpha: f32 = 1, dashed := false) {
	c := box_corners(lo, hi)
	for &p in c {p = to_cam(p)}
	draw_cam_box(c, rgb, fill_alpha, dashed)
}

SIDES :: 8
Ring :: [SIDES]V3

// A tube through rings of points in world space, its near faces filled, with both ends closed.
draw_tube :: proc(rings: []Ring, rgb: u32) {
	c: [6]Ring
	mid: [6]V3
	for r, i in rings {
		for p, j in r {
			c[i][j] = to_cam(p)
			mid[i] += c[i][j] / SIDES
		}
	}
	n := len(rings)
	away :: proc(fc, from: V3) -> bool {
		d := fc - from
		return d.x * fc.x + d.y * fc.y + d.z * fc.z >= 0
	}
	if !away(mid[0], mid[1]) {draw_cam_poly(c[0][:], BG, 1, rgb)}
	if !away(mid[n - 1], mid[n - 2]) {draw_cam_poly(c[n - 1][:], BG, 1, rgb)}
	for i in 0 ..< n - 1 {
		axis := (mid[i] + mid[i + 1]) / 2
		for j in 0 ..< SIDES {
			k := (j + 1) % SIDES
			q := [4]V3{c[i][j], c[i][k], c[i + 1][k], c[i + 1][j]}
			fc := (q[0] + q[1] + q[2] + q[3]) / 4
			// The face's own normal, not just the way out from the axis: a tapering tube's faces look
			// partly along it (the horse's rump lost its lower half from behind, December 30, 2026).
			e, h, out := q[2] - q[0], q[3] - q[1], fc - axis
			normal := V3{e.y * h.z - e.z * h.y, e.z * h.x - e.x * h.z, e.x * h.y - e.y * h.x}
			if normal.x * out.x + normal.y * out.y + normal.z * out.z < 0 {normal = -normal}
			if normal.x * fc.x + normal.y * fc.y + normal.z * fc.z >= 0 {continue}
			draw_cam_poly(q[:], BG, 1, rgb)
		}
	}
}

// A level ring round an upright axis.
ring_at :: proc(x, y, z, r: f32) -> (out: Ring) {
	for i in 0 ..< SIDES {
		a := (f32(i) + 0.5) * 2 * math.PI / SIDES
		out[i] = {x + math.cos(a) * r, y, z + math.sin(a) * r}
	}
	return
}

// Text standing at a point in the world, when near enough to read.
label :: proc(p: V3, s: string, rgb: u32, max_dist: f32) {
	c := to_cam(p)
	if c.z < cam.near || c.z > max_dist {return}
	x, y := project(c)
	if x < -20 || x > W + 20 {return}
	draw_text(x, y + 3, s, rgb, 1, true)
}

// --- Text ----------------------------------------------------------------------------------------

text :: proc(x, y: f32, s: string, rgb: u32 = TEXT, scale: i32 = 1, centered := false) {
	draw_text(x, y, s, rgb, scale, centered)
}

fill_band :: proc(y, h: f32, alpha: f32 = 0.85) {
	pts := [8]f32{-1, y, W + 1, y, W + 1, y + h, -1, y + h}
	poly(&pts[0], 4, BG, alpha, BG, false)
}

draw_hud :: proc() {
	g := &state
	buf: [128]u8
	switch g.screen {
	case .Title:
		fill_band(34, 126)
		text(W / 2, 58, "PICK THE BERRIES", HILITE, 2, true)
		text(W / 2, 75, "Pick them. Pack them. Drive them to market. Sell them.", TEXT, 1, true)
		text(W / 2, 86, "Then do it all again.", TEXT, 1, true)
		text(W / 2, 102, "W/S or Up/Down: walk   Q/E or Left/Right: turn", DIM, 1, true)
		text(W / 2, 113, "A/D: sidestep   Space: use what you face", DIM, 1, true)
		text(W / 2, 124, "F: lift a box, or put a carton back", DIM, 1, true)
		if g.played > 0 {
			text(W / 2, 139, fmt.bprintf(buf[:], "$%d   %d cartons sold   %d %s", g.money, g.sold, g.trips, "trip" if g.trips == 1 else "trips"), TEXT, 1, true)
			if g.message != "" {text(W / 2, 28, g.message, HILITE, 1, true)}
		}
		text(W / 2, 154, "Press Space or tap to go on" if g.played > 0 else "Press Space or tap to start", HILITE, 1, true)
		return
	case .Shop:
		draw_shop()
		return
	case .Play:
	}
	if game.on_road(g) {
		draw_road_hud()
		return
	}
	fill_band(0, 13, 0.7)
	text(4, 9, fmt.bprintf(buf[:], "$%d", g.money), BOX_LINE)
	if g.place == .Farm {
		text(W / 2, 9, fmt.bprintf(buf[:], "CART %d/%d", g.cart, game.cart_cap(g)), TEXT, 1, true)
	} else {
		text(W / 2, 9, fmt.bprintf(buf[:], "%d CARTONS TO SELL", game.unsold(g)), TEXT, 1, true)
	}
	if g.hands == .Carton {
		h := game.hand_units(g)
		text(262, 9, fmt.bprintf(buf[:], "CARTON %d/%d", g.units / h, game.CARTON_UNITS / h), BERRY)
	} else if g.hands == .Armful {
		text(262, 9, fmt.bprintf(buf[:], "HOLDING %d", g.held), BERRY)
	}
	if g.place == .Market && g.order > 0 {
		text(W / 2, 22, fmt.bprintf(buf[:], "\"%d %s, please.\"", g.order, "carton" if g.order == 1 else "cartons"), PERSON_LINE, 1, true)
	}
	draw_held()
	hbuf: [128]u8
	h := game.hint(g, hbuf[:])
	fill_band(H - 13, 14, 0.8)
	if h != "" {text(W / 2, H - 4, h, DIM, 1, true)}
	if g.message != "" {
		fill_band(H - 26, 13, 0.8)
		text(W / 2, H - 16, g.message, HILITE, 1, true)
	}
}

SHOP_Y :: 38
SHOP_STEP :: 11.0

draw_shop :: proc() {
	g := &state
	buf: [128]u8
	fill_band(0, H + 1, 0.94)
	text(12, 20, "SUPPLIES, UPGRADES AND HELPERS", HILITE)
	text(262, 20, fmt.bprintf(buf[:], "$%d", g.money), BOX_LINE)
	for l in 0 ..< game.SHOP_LINES {
		y := f32(SHOP_Y) + f32(l) * SHOP_STEP
		marked := l == g.line
		rgb: u32 = HILITE if marked else TEXT
		if marked {text(12, y, ">", BOX_LINE)}
		if l == 0 {
			text(22, y, "12 boxes with cartons", rgb)
			text(170, y, fmt.bprintf(buf[:], "%d in the shed", g.supplies), DIM)
			text(262, y, fmt.bprintf(buf[:], "$%d", game.BOXES_PER_ROW * game.BOX_COST), rgb)
			continue
		}
		u := game.Upgrade(l - 1)
		text(22, y, game.UPGRADES[u].name, rgb)
		text(170, y, fmt.bprintf(buf[:], "%d of %d", game.level(g, u), game.max_level(u)), DIM)
		if cost, ok := game.upgrade_cost(g, u); ok {
			can := g.money >= game.upgrade_needs(g, u)
			text(262, y, fmt.bprintf(buf[:], "$%d", cost), rgb if can else DIM)
		} else {
			text(262, y, "done", DIM)
		}
	}
	what := "$1 a box and $4 for its 24 cartons."
	if g.line > 0 {what = game.UPGRADES[game.Upgrade(g.line - 1)].what}
	text(W / 2, 176, g.message if g.message != "" else what, HILITE if g.message != "" else TEXT, 1, true)
	text(W / 2, 191, "Up/Down: choose   Space: buy   Esc: close", DIM, 1, true)
}

draw :: proc() {
	clear_screen(BG)
	if game.on_road(&state) {draw_road_scene()} else {draw_yard_scene()}
	draw_hud()
}
