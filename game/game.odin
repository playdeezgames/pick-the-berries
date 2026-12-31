// Rules and state for Pick the Berries. No browser imports: tested natively.
package game

import "core:fmt"
import "core:math"

// The farm and the market are grids of cells seen from above: x runs east, z runs south.
FARM_W :: 13
FARM_D :: 13
MARKET_W :: 11
MARKET_D :: 10

CARTONS_PER_BOX :: 24
STACK :: 4 // boxes in a stack
STACKS_PER_ROW :: 3 // stacks across the cart
MAX_ROWS :: 4
BOXES_PER_ROW :: STACK * STACKS_PER_ROW

// Berries are counted in units: a carton holds 12, a bare hand takes 3.
CARTON_UNITS :: 12
HAND_UNITS := [4]i32{3, 4, 6, 12} // 4, 3, 2, then 1 handful to a carton
BUSH_UNITS :: 36 // a ripe bush fills three cartons
REGROW := [5]f32{0.2, 0.3, 0.45, 0.65, 0.9} // units a second, each bush
MAX_BUSHES :: 36
BUSH_STEP :: 6
FIRST_BUSHES :: 12

BOX_COST :: 5 // a shallow box ($1) and its 24 cartons ($4)
FEED_PER_ROW :: 5
RENT_PER_ROW :: 10
START_MONEY :: 20
MAX_SUPPLIES :: 96
FIRST_PRICE :: 3 // dollars a carton

PICKER_SECONDS :: 12.0 // one picker, one carton
PACKER_SECONDS :: 10.0 // one packed box onto the cart
ARMFUL :: 6
QUEUE_MAX :: 4
STEP_UP_SECONDS :: 0.7 // the next customer walks up to the counter
ARRIVE := [4]f32{8, 6, 4.5, 3.5} // seconds between customers
ORDER_MIN := [4]i32{1, 2, 2, 3}
ORDER_MAX := [4]i32{4, 5, 6, 6}
STALL_BOXES := [3]i32{6, 9, 12}
STALL_HAND_SECONDS := [3]f32{0, 8, 4}

MILE :: 1609.344
MPH :: 0.44704
ROAD_MILES :: 5
ROAD :: f64(ROAD_MILES) * MILE
WALK_MPH := [4]f32{4, 5, 6, 7}
TROT_MPH := [4]f32{8, 10, 12, 14}
ACCEL :: 0.5
BRAKE :: 0.8
STOP_BRAKE :: 0.3

SAVE_VERSION :: 1
SAVE_SECONDS :: 5.0
MAX_AWAY :: 7 * 24 * 3600 // seconds of growing and helping counted after an absence

Dir :: enum u8 {
	North,
	East,
	South,
	West,
}
DIR_DX := [Dir]int{.North = 0, .East = 1, .South = 0, .West = -1}
DIR_DZ := [Dir]int{.North = -1, .East = 0, .South = 1, .West = 0}

Place :: enum u8 {
	Farm,
	To_Market,
	Market,
	To_Farm,
}

Screen :: enum u8 {
	Title,
	Play,
	Shop,
}

// Order matches the numbers in web/index.html.
Command :: enum u8 {
	Forward,
	Back,
	Turn_Left,
	Turn_Right,
	Strafe_Left,
	Strafe_Right,
	Action,
	Lift, // lift a box that is not full yet, or put cartons back
	Close,
}

// Order matches SOUNDS in web/index.html.
Sound :: enum u8 {
	Step,
	Bump,
	Pluck,
	Carton, // a carton is full
	Pick,
	Drop,
	Full, // the cart is full
	Buy,
	Paid,
	Click, // a menu line, or the horse's pace
	Hoof,
	Snort,
	Bell, // a customer
	Arrive,
}

Hands :: enum u8 {
	Empty,
	Carton, // one, being filled (farm)
	Box, // a box with its cartons
	Armful, // full cartons (market)
}

Upgrade :: enum u8 {
	Bushes,
	Compost,
	Hands,
	Cart,
	Horse,
	Pickers,
	Packer,
	Stall_Hand,
	Shelves,
	Sign,
	Price,
}

Upgrade_Info :: struct {
	name:  string,
	what:  string,
	costs: [4]i32, // 0 ends the list
}

UPGRADES := [Upgrade]Upgrade_Info {
	.Bushes     = {"More bushes", "Six more bushes.", {300, 600, 1000, 1500}},
	.Compost    = {"Compost", "Berries grow back faster.", {250, 500, 900, 1500}},
	.Hands      = {"Bigger hands", "Fewer handfuls to a carton.", {200, 600, 1500, 0}},
	.Cart       = {"Longer cart", "One more row: 12 more boxes.", {600, 1200, 2000, 0}},
	.Horse      = {"Better horse", "Walks and trots faster.", {500, 1200, 2500, 0}},
	.Pickers    = {"Hire a picker", "Picks and packs, even while you are away.", {400, 800, 1400, 2200}},
	.Packer     = {"Hire a loader", "Puts packed boxes on the cart.", {500, 0, 0, 0}},
	.Stall_Hand = {"Stall hand", "Unpacks and serves at the market.", {900, 1800, 0, 0}},
	.Shelves    = {"Bigger stall", "Room for three more boxes.", {200, 400, 0, 0}},
	.Sign       = {"Painted sign", "More customers, bigger orders.", {300, 700, 1400, 0}},
	.Price      = {"Finer berries", "One dollar more a carton.", {400, 1000, 2000, 0}},
}

// Shop lines: supplies, then the upgrades.
SHOP_LINES :: 1 + len(Upgrade)

Ground_Box :: struct {
	here:    bool,
	empties: u8,
	full:    u8,
}

// Everything kept between visits, copied byte for byte. Only ever add fields at the END: an older, shorter
// save fills the front and the rest stay zero.
Save :: struct {
	version:   i32,
	saved_at:  f64, // the wall clock, in seconds
	money:     i32,
	levels:    [16]u8, // by Upgrade
	place:     Place,
	px, pz:    i32,
	facing:    Dir,
	hands:     Hands,
	units:     i32, // berries in the carton being filled
	held:      i32, // full cartons in the arms (market)
	held_box:  Ground_Box,
	ground:    [FARM_D][FARM_W]Ground_Box,
	bushes:    [MAX_BUSHES]f32,
	supplies:  i32, // boxes of empty cartons at the shed
	packed:    i32, // boxes the pickers have filled
	open:      i32, // full cartons in the pickers' open box
	has_open:  bool,
	cart:      i32, // boxes on the cart
	stall:     i32, // cartons on the stall's tables
	queue:     i32, // customers, the one at the counter included
	order:     i32, // cartons the one at the counter wants; 0 while walking up
	rng:       u32,
	dist:      f64, // metres along this drive
	trips:     i32, // markets sold out
	sold:      i64, // cartons, ever
	earned:    i64, // dollars, ever
	picked:    i64, // cartons filled by the player, ever
	played:    f64, // seconds
	day_take:  i32, // dollars taken at this market
	served:    i64, // customers, ever
}

Game :: struct {
	using save:  Save,
	screen:      Screen,
	line:        int, // the shop's marked line
	speed:       f32,
	pace:        int, // 0 stand, 1 walk, 2 trot
	stride:      f32, // the horse's legs, in strides
	picker_t:    f32,
	packer_t:    f32,
	stall_t:     f32,
	arrive_t:    f32,
	step_t:      f32,
	save_t:      f32,
	save_due:    bool,
	message:     string,
	message_t:   f32,
	msg_buf:     [96]u8,
	sounds:      [16]Sound,
	sound_count: int,
}

new_game :: proc(seed: u32 = 1) -> Game {
	g: Game
	g.version = SAVE_VERSION
	g.rng = seed | 1
	g.money = START_MONEY
	g.supplies = BOXES_PER_ROW
	for i in 0 ..< FIRST_BUSHES {g.bushes[i] = BUSH_UNITS}
	g.px, g.pz, g.facing = 6, 8, .North
	return g
}

// Takes a save's bytes. False, with the game untouched, when they cannot be used.
restore :: proc(g: ^Game, bytes: []u8, now: f64) -> bool {
	s: Save
	if len(bytes) < 4 || len(bytes) > size_of(Save) {return false}
	dst := ([^]u8)(&s)
	for b, i in bytes {dst[i] = b}
	if s.version != SAVE_VERSION || s.rng == 0 {return false}
	if s.place > max(Place) || s.facing > max(Dir) || s.hands > max(Hands) {return false}
	for u in Upgrade {
		if int(s.levels[int(u)]) > max_level(u) {return false}
	}
	fresh := Game{}
	fresh.save = s
	if s.place == .Farm || s.place == .Market {
		if !inside(&fresh, int(s.px), int(s.pz)) {return false}
	}
	g^ = fresh
	away(g, now - s.saved_at)
	return true
}

level :: proc(g: ^Game, u: Upgrade) -> int {return int(g.levels[int(u)])}

max_level :: proc(u: Upgrade) -> int {
	n := 0
	for c in UPGRADES[u].costs {if c > 0 {n += 1}}
	return n
}

rows :: proc(g: ^Game) -> int {return 1 + level(g, .Cart)}
cart_cap :: proc(g: ^Game) -> i32 {return i32(rows(g) * BOXES_PER_ROW)}
bush_count :: proc(g: ^Game) -> int {return FIRST_BUSHES + BUSH_STEP * level(g, .Bushes)}
price :: proc(g: ^Game) -> i32 {return FIRST_PRICE + i32(level(g, .Price))}
stall_cap :: proc(g: ^Game) -> i32 {return STALL_BOXES[level(g, .Shelves)]}
hand_units :: proc(g: ^Game) -> i32 {return HAND_UNITS[level(g, .Hands)]}
feed :: proc(g: ^Game) -> i32 {return i32(rows(g)) * FEED_PER_ROW}
rent :: proc(g: ^Game) -> i32 {return i32(rows(g)) * RENT_PER_ROW}
on_road :: proc(g: ^Game) -> bool {return g.place == .To_Market || g.place == .To_Farm}
remaining :: proc(g: ^Game) -> f64 {return ROAD - g.dist}

random :: proc(g: ^Game, n: i32) -> i32 {
	g.rng ~= g.rng << 13
	g.rng ~= g.rng >> 17
	g.rng ~= g.rng << 5
	return i32(g.rng % u32(n))
}

say :: proc(g: ^Game, text: string) {
	g.message = text
	g.message_t = 3
}

sayf :: proc(g: ^Game, format: string, args: ..any) {
	say(g, fmt.bprintf(g.msg_buf[:], format, ..args))
}

emit :: proc(g: ^Game, s: Sound) {
	if g.sound_count < len(g.sounds) {
		g.sounds[g.sound_count] = s
		g.sound_count += 1
	}
}

take_sounds :: proc(g: ^Game) -> []Sound {
	n := g.sound_count
	g.sound_count = 0
	return g.sounds[:n]
}

refuse :: proc(g: ^Game, text: string) {
	emit(g, .Bump)
	say(g, text)
}

// --- What is where -----------------------------------------------------------------------------

Thing :: enum u8 {
	Outside,
	Floor,
	Bush,
	Bare, // room for a bush not bought yet
	Supplies,
	Board, // the shop
	Pile, // boxes the pickers have packed
	Cart,
	Horse,
	Counter,
	Table,
	Street, // the customers' side
}

BUSH_ROWS := [3]int{6, 3, 0} // nearest the yard first
CART_X1 :: 7 // one past the cart's front row; it grows west from here
FARM_CART_Z :: 10
MARKET_CART_Z :: 7
COUNTER_Z :: 2
COUNTER_X0 :: 3
COUNTER_X1 :: 8
CUSTOMER_X :: 5

size :: proc(g: ^Game) -> (w, d: int) {
	if g.place == .Market {return MARKET_W, MARKET_D}
	return FARM_W, FARM_D
}

inside :: proc(g: ^Game, x, z: int) -> bool {
	w, d := size(g)
	return x >= 0 && z >= 0 && x < w && z < d
}

cart_z :: proc(g: ^Game) -> int {return MARKET_CART_Z if g.place == .Market else FARM_CART_Z}

bush_cell :: proc(i: int) -> (x, z: int) {
	c := i % 12
	return c if c < 6 else c + 1, BUSH_ROWS[i / 12]
}

bush_index :: proc(x, z: int) -> int {
	if x == 6 || x < 0 || x >= FARM_W {return -1}
	for r, i in BUSH_ROWS {
		if r == z {return i * 12 + (x if x < 6 else x - 1)}
	}
	return -1
}

// Where the longest cart would stand: no boxes are set down there.
cart_ground :: proc(g: ^Game, x, z: int) -> bool {
	cz := cart_z(g)
	return z >= cz && z < cz + 3 && x >= CART_X1 - MAX_ROWS && x < CART_X1 + 2
}

thing :: proc(g: ^Game, x, z: int) -> Thing {
	if !inside(g, x, z) {return .Outside}
	cz := cart_z(g)
	if z >= cz && z < cz + 3 && x >= CART_X1 - rows(g) && x < CART_X1 {return .Cart}
	if z == cz + 1 && (x == CART_X1 || x == CART_X1 + 1) {return .Horse}
	if g.place == .Market {
		if z < COUNTER_Z {return .Street}
		if z == COUNTER_Z {return .Counter if x >= COUNTER_X0 && x < COUNTER_X1 else .Outside}
		if z == COUNTER_Z + 1 && x >= 6 && x <= 8 {return .Table}
		return .Floor
	}
	if x == 0 && z == 8 {return .Supplies}
	if x == 0 && z == 10 {return .Board}
	if x == 0 && z == 12 {return .Pile}
	if i := bush_index(x, z); i >= 0 {return .Bush if i < bush_count(g) else .Bare}
	return .Floor
}

box_at :: proc(g: ^Game, x, z: int) -> ^Ground_Box {
	if g.place != .Farm || !inside(g, x, z) || !g.ground[z][x].here {return nil}
	return &g.ground[z][x]
}

walkable :: proc(g: ^Game, x, z: int) -> bool {
	return thing(g, x, z) == .Floor && box_at(g, x, z) == nil
}

// Would a box here cut the ground around it in two, shutting the player in or out? Checked with the
// cart as it is and at its longest, so that buying a longer one cannot close the way either.
blocks_way :: proc(g: ^Game, x, z: int) -> bool {
	return splits_ground(g, x, z, false) || splits_ground(g, x, z, true)
}

@(private = "file")
splits_ground :: proc(g: ^Game, x, z: int, longest_cart: bool) -> bool {
	open :: proc(g: ^Game, x, z: int, longest_cart: bool) -> bool {
		if !walkable(g, x, z) {return false}
		return !(longest_cart && x < CART_X1 && cart_ground(g, x, z))
	}
	seen: [FARM_D][FARM_W]bool
	stack: [FARM_W * FARM_D][2]int
	seen[z][x] = true // the box: no way through
	started := false
	for d in Dir {
		sx, sz := x + DIR_DX[d], z + DIR_DZ[d]
		if !open(g, sx, sz, longest_cart) || seen[sz][sx] {continue}
		if started {return true} // a side the first flood never reached
		started = true
		seen[sz][sx] = true
		stack[0] = {sx, sz}
		n := 1
		for n > 0 {
			n -= 1
			c := stack[n]
			for e in Dir {
				nx, nz := c.x + DIR_DX[e], c.y + DIR_DZ[e]
				if !open(g, nx, nz, longest_cart) || seen[nz][nx] {continue}
				seen[nz][nx] = true
				stack[n] = {nx, nz}
				n += 1
			}
		}
	}
	return false
}

faced :: proc(g: ^Game) -> (x, z: int) {
	return int(g.px) + DIR_DX[g.facing], int(g.pz) + DIR_DZ[g.facing]
}

turn :: proc(d: Dir, by: int) -> Dir {return Dir((int(d) + by + 4) % 4)}

// --- Money: the player can never be stuck ------------------------------------------------------

// Boxes the farm already has, empty, part filled or full.
boxes_owned :: proc(g: ^Game) -> i32 {
	n := g.supplies + g.packed
	if g.place == .Farm {n += g.cart}
	if g.has_open {n += 1}
	if g.place == .Farm && g.hands == .Box {n += 1}
	for row in g.ground {for b in row {if b.here {n += 1}}}
	return n
}

// What the next cartload still costs. The shop never lets money fall below it.
reserve :: proc(g: ^Game) -> i32 {
	return max(cart_cap(g) - boxes_owned(g), 0) * BOX_COST + feed(g) + rent(g)
}

upgrade_cost :: proc(g: ^Game, u: Upgrade) -> (cost: i32, ok: bool) {
	l := level(g, u)
	if l >= max_level(u) {return 0, false}
	return UPGRADES[u].costs[l], true
}

// Money that must be in hand to buy this: its price and the next load's costs afterwards.
upgrade_needs :: proc(g: ^Game, u: Upgrade) -> i32 {
	cost, ok := upgrade_cost(g, u)
	if !ok {return 0}
	g.levels[int(u)] += 1
	after := reserve(g)
	g.levels[int(u)] -= 1
	return cost + after
}

buy_upgrade :: proc(g: ^Game, u: Upgrade) -> bool {
	cost, ok := upgrade_cost(g, u)
	if !ok {
		refuse(g, "You have the best there is.")
		return false
	}
	if g.money < upgrade_needs(g, u) {
		if g.money >= cost {
			emit(g, .Bump)
			sayf(g, "Keep $%d back for the next load.", upgrade_needs(g, u) - cost)
		} else {
			refuse(g, "Not enough money.")
		}
		return false
	}
	g.money -= cost
	g.levels[int(u)] += 1
	if u == .Bushes {
		for i in bush_count(g) - BUSH_STEP ..< bush_count(g) {g.bushes[i] = BUSH_UNITS / 2}
	}
	emit(g, .Buy)
	say(g, UPGRADES[u].what)
	g.save_due = true
	return true
}

// Up to a row's worth of boxes, each with 24 empty cartons.
buy_supplies :: proc(g: ^Game) -> int {
	n := 0
	for n < BOXES_PER_ROW && g.supplies < MAX_SUPPLIES {
		g.money -= BOX_COST
		g.supplies += 1
		if g.money < reserve(g) {
			g.money += BOX_COST
			g.supplies -= 1
			break
		}
		n += 1
	}
	if n == 0 {
		refuse(g, "The shed is full." if g.supplies >= MAX_SUPPLIES else "You need that money for feed and rent.")
	} else {
		emit(g, .Buy)
		sayf(g, "%d boxes with cartons, $%d.", n, n * BOX_COST)
		g.save_due = true
	}
	return n
}

// --- Controls ----------------------------------------------------------------------------------

press :: proc(g: ^Game, cmd: Command) {
	switch g.screen {
	case .Title:
		if cmd == .Action {
			g.screen = .Play
			g.save_due = true
		}
		return
	case .Shop:
		#partial switch cmd {
		case .Forward:
			g.line = (g.line + SHOP_LINES - 1) % SHOP_LINES
			emit(g, .Click)
		case .Back:
			g.line = (g.line + 1) % SHOP_LINES
			emit(g, .Click)
		case .Action:
			if g.line == 0 {buy_supplies(g)} else {buy_upgrade(g, Upgrade(g.line - 1))}
		case:
			g.screen = .Play
			g.message = ""
		}
		return
	case .Play:
	}
	if on_road(g) {
		#partial switch cmd {
		case .Forward:
			if g.pace < 2 {
				g.pace += 1
				emit(g, .Click)
			}
		case .Back:
			if g.pace > 0 {
				g.pace -= 1
				emit(g, .Click)
			}
		case .Action:
			emit(g, .Snort)
		}
		return
	}
	switch cmd {
	case .Forward:
		step_toward(g, g.facing)
	case .Back:
		step_toward(g, turn(g.facing, 2))
	case .Turn_Left:
		g.facing = turn(g.facing, -1)
	case .Turn_Right:
		g.facing = turn(g.facing, 1)
	case .Strafe_Left:
		step_toward(g, turn(g.facing, -1))
	case .Strafe_Right:
		step_toward(g, turn(g.facing, 1))
	case .Action:
		if g.place == .Farm {farm_action(g)} else {market_action(g)}
	case .Lift:
		if g.place == .Farm {farm_lift(g)} else {put_back(g)}
	case .Close:
	}
}

step_toward :: proc(g: ^Game, d: Dir) {
	nx, nz := int(g.px) + DIR_DX[d], int(g.pz) + DIR_DZ[d]
	if walkable(g, nx, nz) {
		g.px, g.pz = i32(nx), i32(nz)
		emit(g, .Step)
	} else {
		emit(g, .Bump)
	}
}

// --- The farm ----------------------------------------------------------------------------------

farm_action :: proc(g: ^Game) {
	x, z := faced(g)
	if b := box_at(g, x, z); b != nil {
		use_box(g, b)
		return
	}
	switch thing(g, x, z) {
	case .Bush:
		pick(g, bush_index(x, z))
	case .Supplies:
		if g.hands == .Empty {
			if g.supplies == 0 {
				refuse(g, "No boxes left. Buy more at the board.")
				return
			}
			g.supplies -= 1
			g.hands = .Box
			g.held_box = {true, CARTONS_PER_BOX, 0}
			emit(g, .Pick)
		} else if g.hands == .Box && g.held_box.full == 0 {
			g.supplies += 1
			g.hands = .Empty
			emit(g, .Drop)
		} else {
			refuse(g, "Your hands are full.")
		}
	case .Board:
		g.screen = .Shop
		emit(g, .Click)
	case .Pile:
		if g.hands == .Box && g.held_box.full == CARTONS_PER_BOX {
			g.packed += 1
			g.hands = .Empty
			emit(g, .Drop)
		} else if g.hands != .Empty {
			refuse(g, "Only full boxes go here.")
		} else if g.packed == 0 {
			refuse(g, "No packed boxes here.")
		} else {
			g.packed -= 1
			g.hands = .Box
			g.held_box = {true, 0, CARTONS_PER_BOX}
			emit(g, .Pick)
		}
	case .Cart:
		load_cart(g)
	case .Horse:
		emit(g, .Snort)
	case .Floor:
		if g.hands != .Box {
			refuse(g, "Nothing there.")
		} else if cart_ground(g, x, z) {
			refuse(g, "Keep the cart's ground clear.")
		} else if blocks_way(g, x, z) {
			refuse(g, "A box there would block the way.")
		} else {
			g.ground[z][x] = g.held_box
			g.hands = .Empty
			emit(g, .Drop)
		}
	case .Bare:
		refuse(g, "Bare soil. There is room for a bush here.")
	case .Outside, .Counter, .Table, .Street:
		refuse(g, "The fence.")
	}
}

use_box :: proc(g: ^Game, b: ^Ground_Box) {
	room := CARTONS_PER_BOX - b.empties - b.full
	switch g.hands {
	case .Empty:
		if b.empties > 0 {
			b.empties -= 1
			g.hands = .Carton
			g.units = 0
			emit(g, .Pick)
		} else {
			lift(g, b)
		}
	case .Carton:
		if room == 0 {
			refuse(g, "That box has no room.")
		} else if g.units == 0 {
			b.empties += 1
			g.hands = .Empty
			emit(g, .Drop)
		} else if g.units < CARTON_UNITS {
			refuse(g, "Fill the carton first.")
		} else {
			b.full += 1
			g.units = 0
			emit(g, .Drop)
			if b.empties > 0 {b.empties -= 1} else { 	// the next empty carton, in the same movement
				g.hands = .Empty
				if b.full == CARTONS_PER_BOX {say(g, "That box is full. Put it on the cart.")}
			}
		}
	case .Box:
		refuse(g, "There is a box there already.")
	case .Armful:
	}
}

lift :: proc(g: ^Game, b: ^Ground_Box) {
	g.held_box = b^
	b^ = {}
	g.hands = .Box
	emit(g, .Pick)
}

farm_lift :: proc(g: ^Game) {
	x, z := faced(g)
	b := box_at(g, x, z)
	if g.hands == .Box {
		farm_action(g)
	} else if b == nil {
		refuse(g, "No box there to lift.")
	} else if g.hands == .Carton && g.units == 0 && b.empties + b.full < CARTONS_PER_BOX {
		b.empties += 1 // the empty carton goes back in, and the box comes up
		lift(g, b)
	} else if g.hands != .Empty {
		refuse(g, "Fill the carton and put it in first.")
	} else {
		lift(g, b)
	}
}

pick :: proc(g: ^Game, i: int) {
	if g.hands == .Box {
		refuse(g, "Set the box down first.")
		return
	}
	if g.hands != .Carton {
		refuse(g, "You need a carton. Take one from a box.")
		return
	}
	need := CARTON_UNITS - g.units
	if need <= 0 {
		refuse(g, "The carton is full. Put it in the box.")
		return
	}
	ripe := i32(g.bushes[i])
	want := min(hand_units(g), need)
	n := min(want, ripe)
	if n < min(want, HAND_UNITS[0]) {
		refuse(g, "Picked clean. The berries will grow back.")
		return
	}
	g.bushes[i] -= f32(n)
	g.units += n
	if g.units >= CARTON_UNITS {
		g.picked += 1
		emit(g, .Carton)
	} else {
		emit(g, .Pluck)
	}
}

load_cart :: proc(g: ^Game) {
	if g.hands == .Box {
		if g.held_box.full < CARTONS_PER_BOX {
			refuse(g, "Only full boxes go on the cart.")
		} else if g.cart >= cart_cap(g) {
			refuse(g, "The cart is full.")
		} else {
			g.hands = .Empty
			g.cart += 1
			emit(g, .Drop)
			cart_loaded(g)
		}
		return
	}
	if g.cart < cart_cap(g) {
		emit(g, .Bump)
		sayf(g, "The cart needs %d more boxes.", cart_cap(g) - g.cart)
		return
	}
	if g.hands == .Carton {
		refuse(g, "Put the carton back in its box first.")
		return
	}
	g.money -= feed(g)
	set_off(g, .To_Market)
	sayf(g, "Horse feed, $%d. Up to walk on.", feed(g))
}

cart_loaded :: proc(g: ^Game) {
	if g.cart < cart_cap(g) {return}
	emit(g, .Full)
	say(g, "The cart is full. Empty hands on the cart to set off.")
	g.save_due = true
}

set_off :: proc(g: ^Game, to: Place) {
	g.place = to
	g.dist, g.speed, g.pace = 0, 0, 0
	emit(g, .Snort)
	g.save_due = true
}

// --- The market --------------------------------------------------------------------------------

// Every carton not sold yet.
unsold :: proc(g: ^Game) -> i32 {
	n := g.cart * CARTONS_PER_BOX + g.stall + g.held
	if g.hands == .Box {n += CARTONS_PER_BOX}
	return n
}

stall_room :: proc(g: ^Game) -> bool {
	return g.stall + CARTONS_PER_BOX <= stall_cap(g) * CARTONS_PER_BOX
}

market_action :: proc(g: ^Game) {
	x, z := faced(g)
	#partial switch thing(g, x, z) {
	case .Cart:
		if unsold(g) == 0 {
			set_off(g, .To_Farm)
			say(g, "Home with an empty cart. Up to walk on.")
		} else if g.hands == .Armful {
			refuse(g, "Put the cartons back first (F).")
		} else if g.hands == .Box {
			g.cart += 1
			g.hands = .Empty
			emit(g, .Drop)
		} else if g.cart == 0 {
			refuse(g, "The cart is empty, but the stall is not.")
		} else {
			g.cart -= 1
			g.hands = .Box
			g.held_box = {true, 0, CARTONS_PER_BOX}
			emit(g, .Pick)
		}
	case .Table:
		if g.hands == .Box {
			if !stall_room(g) {
				refuse(g, "No room on the tables yet.")
				return
			}
			g.stall += CARTONS_PER_BOX
			g.hands = .Empty
			emit(g, .Drop)
		} else if g.held >= ARMFUL {
			refuse(g, "That is all you can hold.")
		} else if g.stall == 0 {
			refuse(g, "Bring a box from the cart.")
		} else {
			g.stall -= 1
			g.held += 1
			g.hands = .Armful
			emit(g, .Pick)
		}
	case .Counter:
		if g.order == 0 {
			refuse(g, "Nobody is waiting.")
		} else if g.hands == .Box {
			refuse(g, "Put the box on a table first.")
		} else if g.held < g.order {
			emit(g, .Bump)
			sayf(g, "They want %d. You have %d.", g.order, g.held)
		} else {
			g.held -= g.order
			if g.held == 0 {g.hands = .Empty}
			sell(g)
		}
	case .Horse:
		emit(g, .Snort)
	case .Floor:
		refuse(g, "Nothing there.")
	case:
		refuse(g, "The fence.")
	}
}

put_back :: proc(g: ^Game) {
	x, z := faced(g)
	if thing(g, x, z) != .Table || g.hands != .Armful {
		refuse(g, "Face a table to put cartons back.")
		return
	}
	g.held -= 1
	g.stall += 1
	if g.held == 0 {g.hands = .Empty}
	emit(g, .Drop)
}

// The one at the counter pays for the order, which has already left the arms or the table.
sell :: proc(g: ^Game) {
	paid := g.order * price(g)
	g.money += paid
	g.earned += i64(paid)
	g.day_take += paid
	g.sold += i64(g.order)
	g.served += 1
	g.queue -= 1
	g.order = 0
	g.step_t = 0
	emit(g, .Paid)
	if unsold(g) == 0 {
		g.queue = 0
		g.trips += 1
		sayf(g, "Sold out: $%d today. Face the cart to go home.", g.day_take)
	} else {
		sayf(g, "$%d. Thank you!", paid)
	}
	g.save_due = true
}

// --- Time --------------------------------------------------------------------------------------

update :: proc(g: ^Game, dt: f32) {
	if g.message_t > 0 {
		g.message_t -= dt
		if g.message_t <= 0 {g.message = ""}
	}
	work(g, dt)
	if g.screen == .Title {return}
	g.played += f64(dt)
	if on_road(g) {drive(g, dt)}
	g.save_t += dt
	if g.save_t >= SAVE_SECONDS {
		g.save_t = 0
		g.save_due = true
	}
}

// The bushes, the helpers and the customers. This also runs for time spent with the page closed.
work :: proc(g: ^Game, dt: f32) {
	for i in 0 ..< bush_count(g) {
		g.bushes[i] = min(g.bushes[i] + REGROW[level(g, .Compost)] * dt, BUSH_UNITS)
	}
	if n := level(g, .Pickers); n > 0 {
		g.picker_t += dt * f32(n)
		for g.picker_t >= PICKER_SECONDS {
			if !picker_carton(g) {
				g.picker_t = PICKER_SECONDS // waiting for berries or boxes
				break
			}
			g.picker_t -= PICKER_SECONDS
		}
	}
	if level(g, .Packer) > 0 && g.place == .Farm && g.packed > 0 && g.cart < cart_cap(g) {
		g.packer_t += dt
		if g.packer_t >= PACKER_SECONDS {
			g.packer_t = 0
			g.packed -= 1
			g.cart += 1
			cart_loaded(g)
		}
	}
	if g.place == .Market {market_work(g, dt)}
}

picker_carton :: proc(g: ^Game) -> bool {
	best := 0
	for i in 1 ..< bush_count(g) {
		if g.bushes[i] > g.bushes[best] {best = i}
	}
	if g.bushes[best] < CARTON_UNITS {return false}
	if !g.has_open {
		if g.supplies == 0 {return false}
		g.supplies -= 1
		g.has_open = true
		g.open = 0
	}
	g.bushes[best] -= CARTON_UNITS
	g.open += 1
	if g.open == CARTONS_PER_BOX {
		g.has_open = false
		g.open = 0
		g.packed += 1
	}
	return true
}

market_work :: proc(g: ^Game, dt: f32) {
	left := unsold(g)
	if left == 0 {return}
	sign := level(g, .Sign)
	if g.queue < QUEUE_MAX {
		g.arrive_t += dt
		if g.arrive_t >= ARRIVE[sign] {
			g.arrive_t = 0
			g.queue += 1
		}
	}
	if g.queue > 0 && g.order == 0 {
		g.step_t += dt
		if g.step_t >= STEP_UP_SECONDS {
			g.order = min(ORDER_MIN[sign] + random(g, ORDER_MAX[sign] - ORDER_MIN[sign] + 1), left)
			emit(g, .Bell)
		}
	}
	hand := level(g, .Stall_Hand)
	if hand == 0 {return}
	g.stall_t += dt
	if g.stall_t < STALL_HAND_SECONDS[hand] {return}
	if g.order > 0 && g.stall >= g.order {
		g.stall_t = 0
		g.stall -= g.order
		sell(g)
	} else if g.cart > 0 && stall_room(g) {
		g.stall_t = 0
		g.cart -= 1
		g.stall += CARTONS_PER_BOX
	}
}

// Time passed with the page closed or hidden: berries grow and helpers work; the cart does not move.
away :: proc(g: ^Game, seconds: f64) {
	if !(seconds >= 1) {return}
	packed, take := g.packed + g.cart, g.earned
	for _ in 0 ..< int(min(seconds, MAX_AWAY)) {work(g, 1)}
	g.sound_count = 0
	if g.place != .Market && g.packed + g.cart > packed {
		sayf(g, "While you were away: %d boxes packed.", g.packed + g.cart - packed)
	} else if g.earned > take {
		sayf(g, "While you were away: $%d taken at the stall.", g.earned - take)
	}
	g.save_due = true
}

pace_mph :: proc(g: ^Game) -> f32 {
	l := level(g, .Horse)
	switch g.pace {
	case 1:
		return WALK_MPH[l]
	case 2:
		return TROT_MPH[l]
	}
	return 0
}

drive :: proc(g: ^Game, dt: f32) {
	target := min(pace_mph(g) * MPH, f32(math.sqrt(2 * STOP_BRAKE * max(remaining(g), 0))))
	if g.speed < target {
		g.speed = min(g.speed + ACCEL * dt, target)
	} else {
		g.speed = max(g.speed - BRAKE * dt, target)
	}
	g.dist += f64(g.speed * dt)
	before := g.stride
	g.stride += g.speed * dt / (1.7 if g.speed < 2.6 else 2.4) // metres to a stride
	if int(g.stride * 4) != int(before * 4) && g.speed > 0.2 {emit(g, .Hoof)}
	if g.stride > 1000 {g.stride -= 1000}
	if remaining(g) < 0.5 && g.speed < 0.6 {arrive(g)}
}

arrive :: proc(g: ^Game) {
	g.speed, g.pace, g.dist = 0, 0, 0
	emit(g, .Arrive)
	if g.place == .To_Market {
		g.place = .Market
		g.px, g.pz, g.facing = 6, 6, .South
		g.queue, g.order, g.day_take = 0, 0, 0
		g.arrive_t, g.step_t, g.stall_t = 0, 0, 0
		g.money -= rent(g)
		sayf(g, "The market. Stall rent, $%d. Unload the cart.", rent(g))
	} else {
		g.place = .Farm
		g.px, g.pz, g.facing = 5, 9, .North
		// Never arrive inside a box left standing there.
		search: for z in 7 ..= 9 {
			for x in 1 ..< FARM_W {
				if walkable(g, int(g.px), int(g.pz)) {break search}
				g.px, g.pz = i32(x), i32(z)
			}
		}
		say(g, "Home. Now do it all again.")
	}
	g.save_due = true
}

// --- The hint line: what is faced, and what Space does ------------------------------------------

hint :: proc(g: ^Game, buf: []u8) -> string {
	x, z := faced(g)
	if b := box_at(g, x, z); b != nil {
		if g.hands == .Carton && g.units >= CARTON_UNITS {return "Space: put the carton in the box"}
		if g.hands == .Empty && b.empties > 0 {
			return fmt.bprintf(buf, "Box, %d of 24 full.  Space: take a carton  F: lift the box", b.full)
		}
		if g.hands == .Empty {return "A full box.  Space: lift it"}
		if g.hands == .Carton && g.units == 0 && b.empties + b.full < CARTONS_PER_BOX {
			return fmt.bprintf(buf, "Box, %d of 24 full.  Space: put the carton back  F: lift the box", b.full)
		}
		return fmt.bprintf(buf, "Box, %d of 24 full", b.full)
	}
	switch thing(g, x, z) {
	case .Bush:
		n := i32(g.bushes[bush_index(x, z)]) / hand_units(g)
		if g.hands == .Carton && g.units >= CARTON_UNITS {return "The carton is full.  Put it in a box"}
		if g.hands == .Carton {
			return fmt.bprintf(buf, "Bush, %d %s.  Space: pick", n, "handful" if n == 1 else "handfuls")
		}
		if g.hands == .Box {return "Bush.  Set the box down near it"}
		return "Bush.  Take a carton from a box to pick"
	case .Supplies:
		return fmt.bprintf(buf, "Shed, %d boxes with cartons.  Space: take or return one", g.supplies)
	case .Board:
		return "The board.  Space: supplies, upgrades and helpers"
	case .Pile:
		return fmt.bprintf(buf, "Packed boxes: %d", g.packed)
	case .Cart:
		if g.place == .Farm {
			if g.cart >= cart_cap(g) {return fmt.bprintf(buf, "The cart is full.  Space: drive to market (feed $%d)", feed(g))}
			return fmt.bprintf(buf, "Cart, %d of %d boxes", g.cart, cart_cap(g))
		}
		if unsold(g) == 0 {return "Sold out.  Space: drive home"}
		return fmt.bprintf(buf, "Cart, %d boxes left.  Space: take one", g.cart)
	case .Horse:
		return "The horse"
	case .Counter:
		if g.order > 0 {return fmt.bprintf(buf, "\"%d %s, please.\"  $%d.  Space: hand over", g.order, "carton" if g.order == 1 else "cartons", g.order * price(g))}
		return "The counter"
	case .Table:
		if g.hands == .Box {return "Space: put the box on the tables"}
		return fmt.bprintf(buf, "Tables, %d cartons.  Space: take one  F: put one back", g.stall)
	case .Floor:
		if g.hands == .Box && g.place == .Farm {
			if cart_ground(g, x, z) {return "The cart's ground.  No box here"}
			if blocks_way(g, x, z) {return "A box here would block the way"}
			return "Space: set the box down"
		}
	case .Bare:
		return "Bare soil, room for a bush"
	case .Outside, .Street:
	}
	return ""
}
