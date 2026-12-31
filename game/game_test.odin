#+build !js
package game

import "core:testing"

// Walks to a cell beside (x, z) and faces it, with real commands.
go_face :: proc(g: ^Game, x, z: int) -> bool {
	W :: FARM_W
	prev: [W * FARM_D]int
	for &p in prev {p = -1}
	start := int(g.pz) * W + int(g.px)
	queue: [W * FARM_D]int
	head, tail := 0, 1
	queue[0] = start
	prev[start] = start
	goal := -1
	for head < tail && goal < 0 {
		c := queue[head]
		head += 1
		cx, cz := c % W, c / W
		for d in Dir {
			nx, nz := cx + DIR_DX[d], cz + DIR_DZ[d]
			if nx == x && nz == z {
				goal = c
				break
			}
			if walkable(g, nx, nz) && prev[nz * W + nx] < 0 {
				prev[nz * W + nx] = c
				queue[tail] = nz * W + nx
				tail += 1
			}
		}
	}
	if goal < 0 {return false}
	path: [W * FARM_D]int
	n := 0
	for c := goal; c != start; c = prev[c] {
		path[n] = c
		n += 1
	}
	for i := n - 1; i >= 0; i -= 1 {
		face(g, path[i] % W, path[i] / W)
		press(g, .Forward)
	}
	face(g, x, z)
	return true
}

face :: proc(g: ^Game, x, z: int) {
	for _ in 0 ..< 4 {
		fx, fz := faced(g)
		if fx == x && fz == z {return}
		press(g, .Turn_Right)
	}
}

// Fills and loads boxes until the cart is full, the player's way.
load_whole_cart :: proc(t: ^testing.T, g: ^Game) {
	BX, BZ :: 6, 8
	guard := 0
	for g.cart < cart_cap(g) {
		guard += 1
		if guard > 60 {testing.fail_now(t, "cart never filled")}
		testing.expect(t, go_face(g, 0, 8))
		press(g, .Action)
		testing.expect_value(t, g.hands, Hands.Box)
		testing.expect(t, go_face(g, BX, BZ))
		press(g, .Action)
		press(g, .Action) // the first carton
		testing.expect_value(t, g.hands, Hands.Carton)
		waited := 0
		for g.hands == .Carton {
			for g.units < CARTON_UNITS {
				best := 0
				for i in 0 ..< bush_count(g) {if g.bushes[i] > g.bushes[best] {best = i}}
				if g.bushes[best] < 3 {
					update(g, 1)
					waited += 1
					if waited > 5000 {testing.fail_now(t, "berries never grew back")}
					continue
				}
				bx, bz := bush_cell(best)
				if !go_face(g, bx, bz) {testing.fail_now(t, "bush out of reach")}
				press(g, .Action)
			}
			go_face(g, BX, BZ)
			press(g, .Action)
		}
		press(g, .Action) // lift the full box
		testing.expect_value(t, g.held_box.full, u8(CARTONS_PER_BOX))
		testing.expect(t, go_face(g, 6, 10))
		press(g, .Action)
	}
}

drive_all :: proc(t: ^testing.T, g: ^Game) -> f32 {
	from := g.place
	press(g, .Forward)
	press(g, .Forward)
	secs: f32
	for g.place == from {
		update(g, 1.0 / 30)
		secs += 1.0 / 30
		if secs > 20000 {testing.fail_now(t, "never arrived")}
	}
	return secs
}

sell_all :: proc(t: ^testing.T, g: ^Game) {
	guard := 0
	for unsold(g) > 0 {
		guard += 1
		if guard > 100000 {testing.fail_now(t, "never sold out")}
		if g.hands == .Empty && g.cart > 0 && stall_room(g) {
			go_face(g, 6, 7)
			press(g, .Action)
			go_face(g, 6, 3)
			press(g, .Action)
			continue
		}
		if g.order == 0 {
			update(g, 0.5)
			continue
		}
		if g.held < g.order {
			if g.stall == 0 { 	// short: put these back to free the hands for a box
				go_face(g, 6, 3)
				for g.hands == .Armful {press(g, .Lift)}
				continue
			}
			go_face(g, 6, 3)
			press(g, .Action)
			continue
		}
		go_face(g, 5, 2)
		press(g, .Action)
	}
}

@(test)
a_whole_round :: proc(t: ^testing.T) {
	g := new_game(7)
	press(&g, .Action)
	load_whole_cart(t, &g)
	testing.expect_value(t, g.cart, 12)
	testing.expect_value(t, g.picked, 288)
	testing.expect_value(t, g.supplies, 0)
	go_face(&g, 6, 10)
	press(&g, .Action)
	testing.expect_value(t, g.place, Place.To_Market)
	testing.expect_value(t, g.money, START_MONEY - FEED_PER_ROW)
	secs := drive_all(t, &g)
	testing.expect(t, secs > 36 * 60 && secs < 40 * 60, "five miles at a trot takes about 38 minutes")
	testing.expect_value(t, g.place, Place.Market)
	testing.expect_value(t, g.money, START_MONEY - FEED_PER_ROW - RENT_PER_ROW)
	sell_all(t, &g)
	testing.expect_value(t, g.sold, 288)
	testing.expect_value(t, g.earned, 864)
	testing.expect_value(t, g.money, 864 + 5)
	testing.expect_value(t, g.queue, 0)
	go_face(&g, 6, 7)
	press(&g, .Action)
	testing.expect_value(t, g.place, Place.To_Farm)
	drive_all(t, &g)
	testing.expect_value(t, g.place, Place.Farm)
	testing.expect_value(t, g.trips, 1)
	// And again, with a longer cart.
	testing.expect(t, buy_upgrade(&g, .Cart) == false || g.money >= reserve(&g))
	for boxes_owned(&g) < cart_cap(&g) {testing.expect(t, buy_supplies(&g) > 0)}
	load_whole_cart(t, &g)
	testing.expect_value(t, g.cart, cart_cap(&g))
	testing.expect(t, g.money >= feed(&g) + rent(&g))
}

@(test)
spending_never_strands_you :: proc(t: ^testing.T) {
	// Any order of purchases with any money leaves enough for the next load.
	for seed in u32(1) ..= 400 {
		g := new_game(seed)
		g.supplies = random(&g, 5)
		g.money = reserve(&g) + random(&g, 6000)
		for _ in 0 ..< 60 {
			n := random(&g, SHOP_LINES)
			if n == 0 {buy_supplies(&g)} else {buy_upgrade(&g, Upgrade(n - 1))}
			testing.expect(t, g.money >= reserve(&g))
		}
		for boxes_owned(&g) < cart_cap(&g) {
			if buy_supplies(&g) == 0 {testing.fail_now(t, "cannot afford the next load")}
		}
		testing.expect(t, g.money >= feed(&g) + rent(&g))
	}
	// And the poorest full cart earns more than the dearest next one costs.
	testing.expect(t, BOXES_PER_ROW * CARTONS_PER_BOX * FIRST_PRICE > MAX_ROWS * (BOXES_PER_ROW * BOX_COST + FEED_PER_ROW + RENT_PER_ROW))
}

@(test)
handfuls :: proc(t: ^testing.T) {
	for want, l in ([4]int{4, 3, 2, 1}) {
		g := new_game()
		g.levels[int(Upgrade.Hands)] = u8(l)
		g.hands = .Carton
		n := 0
		for g.units < CARTON_UNITS {
			pick(&g, 0)
			n += 1
		}
		testing.expect_value(t, n, want)
		testing.expect_value(t, g.bushes[0], BUSH_UNITS - CARTON_UNITS)
	}
}

@(test)
a_box_can_move_half_full :: proc(t: ^testing.T) {
	g := new_game()
	g.screen = .Play
	g.px, g.pz, g.facing = 6, 8, .East
	g.ground[8][7] = {true, 10, 14}
	press(&g, .Action)
	testing.expect_value(t, g.hands, Hands.Carton)
	press(&g, .Lift)
	testing.expect_value(t, g.held_box, Ground_Box{true, 10, 14})
	press(&g, .Forward)
	press(&g, .Turn_Right)
	press(&g, .Action)
	testing.expect_value(t, g.ground[9][7], Ground_Box{true, 10, 14})
	testing.expect_value(t, g.hands, Hands.Empty)
}

@(test)
helpers_work_while_away :: proc(t: ^testing.T) {
	g := new_game()
	g.levels[int(Upgrade.Pickers)] = 2
	g.levels[int(Upgrade.Packer)] = 1
	g.place = .To_Market
	g.dist = 1000
	g.saved_at = 5000
	bytes := ([^]u8)(&g.save)[:size_of(Save)]
	h: Game
	testing.expect(t, restore(&h, bytes, 5000 + 6 * 3600))
	testing.expect_value(t, h.dist, 1000) // the cart waited
	testing.expect_value(t, h.packed, 12) // every box in the shed
	testing.expect_value(t, h.cart, 0)
	testing.expect_value(t, h.bushes[0], BUSH_UNITS)
	h.place = .Farm
	away(&h, 3600)
	testing.expect_value(t, h.cart, 12)
	// The clock going backwards does nothing, and a broken save is refused.
	testing.expect(t, restore(&h, bytes, 10))
	testing.expect(t, !restore(&h, bytes[:3], 10))
}

@(test)
stall_hand_sells_out :: proc(t: ^testing.T) {
	g := new_game(3)
	g.screen = .Play
	g.place = .Market
	g.cart = 12
	g.levels[int(Upgrade.Stall_Hand)] = 1
	away(&g, 3600 * 3)
	testing.expect_value(t, unsold(&g), 0)
	testing.expect_value(t, g.sold, 288)
	testing.expect_value(t, g.trips, 1)
}

@(test)
every_bush_can_be_reached :: proc(t: ^testing.T) {
	g := new_game()
	g.screen = .Play
	g.levels[int(Upgrade.Bushes)] = 4
	g.levels[int(Upgrade.Cart)] = 3
	testing.expect_value(t, bush_count(&g), MAX_BUSHES)
	for i in 0 ..< MAX_BUSHES {
		x, z := bush_cell(i)
		testing.expect_value(t, bush_index(x, z), i)
		testing.expect(t, go_face(&g, x, z))
	}
	for c in ([][2]int{{0, 8}, {0, 10}, {0, 12}, {3, 10}, {8, 11}}) {testing.expect(t, go_face(&g, c[0], c[1]))}
}

@(test)
a_box_never_blocks_the_way :: proc(t: ^testing.T) {
	// The lane between the bushes: set down there, a box shut the player in behind it.
	g := new_game()
	g.screen = .Play
	g.hands = .Box
	g.held_box = {true, CARTONS_PER_BOX, 0}
	g.px, g.pz, g.facing = 6, 5, .South
	press(&g, .Action)
	testing.expect_value(t, g.hands, Hands.Box)
	testing.expect(t, box_at(&g, 6, 6) == nil)
	press(&g, .Forward)
	testing.expect_value(t, g.pz, 6)

	// Boxes set down anywhere the game allows, in any order and number: all the open ground stays
	// one piece, now and with the longest cart.
	for seed in u32(1) ..= 100 {
		h := new_game(seed)
		h.screen = .Play
		h.levels[int(Upgrade.Bushes)] = u8(random(&h, 5))
		h.levels[int(Upgrade.Cart)] = u8(random(&h, 4))
		placed := 0
		for _ in 0 ..< 400 {
			x, z := int(random(&h, FARM_W)), int(random(&h, FARM_D))
			if !walkable(&h, x, z) || cart_ground(&h, x, z) || blocks_way(&h, x, z) {continue}
			h.ground[z][x] = {true, CARTONS_PER_BOX, 0}
			placed += 1
			testing.expect_value(t, ground_pieces(&h), 1)
		}
		testing.expect(t, placed > 10)
		h.levels[int(Upgrade.Cart)] = 3
		testing.expect_value(t, ground_pieces(&h), 1)
	}
}

ground_pieces :: proc(g: ^Game) -> int {
	flood :: proc(g: ^Game, seen: ^[FARM_D][FARM_W]bool, x, z: int) {
		if !walkable(g, x, z) || seen[z][x] {return}
		seen[z][x] = true
		for d in Dir {flood(g, seen, x + DIR_DX[d], z + DIR_DZ[d])}
	}
	seen: [FARM_D][FARM_W]bool
	n := 0
	for z in 0 ..< FARM_D {
		for x in 0 ..< FARM_W {
			if walkable(g, x, z) && !seen[z][x] {
				n += 1
				flood(g, &seen, x, z)
			}
		}
	}
	return n
}
