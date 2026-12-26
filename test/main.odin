// Plays the cartridge in the VCS Emulator beside the real game's rules (../queens-puzzle-of-splorr/odin) and compares the
// two after every push of the stick: the queens, the squares they reach and the ways found, and the board's pixels.
// play WAYS SEED [folder for pictures]
package main

import "core:fmt"
import "core:math/rand"
import "core:os"
import "core:strconv"
import "core:strings"
import qp "qp:odin"
import "vcs:vcs"

c: vcs.Console
g: qp.Game
all: [qp.WAYS]qp.Way
names: map[string]int
folder: string
frames_bad, pushes, screens, refusals, lifts, stucks, again: int
low_sp: u8 = 255
first_line: int

at :: proc(name: string, i := 0) -> int {return int(c.riot.ram[names[name] - 0x80 + i])}
cursor :: proc() -> int {return at("cy") * 8 + at("cx")}

frame :: proc(stick: vcs.Joystick = {}) {
	c.input.joy[0] = stick
	// Stops near the end of overscan: the stick has been read, and c.picture shows the board as it was before that.
	start := c.frames
	for c.frames == start || c.tia.since_frame < 257 {
		if c.frames > start + 3 {fail("frames of only", c.frame_lines, "lines, mode", at("mode"))}
		vcs.run_lines(&c, 1)
		if c.frames > 2 {low_sp = min(low_sp, c.cpu.sp)}
		if c.cpu.jammed {fail("the processor stopped")}
	}
	c.audio_count = 0
	if c.frames > 3 && c.frame_lines != 262 {
		frames_bad += 1
		if frames_bad < 6 {fmt.println("frame", c.frames, "has", c.frame_lines, "lines, mode", at("mode"))}
	}
}

// Pushes and lets go.
tap :: proc(stick: vcs.Joystick) {
	frame(stick)
	frame()
}

flick :: proc(s: vcs.Switch) {
	c.input.switches = {s}
	frame()
	c.input.switches = {}
	frame()
}

fail :: proc(what: ..any) {
	fmt.println(..what)
	picture("wrong")
	os.exit(1)
}

picture :: proc(name: string) {
	if folder == "" {return}
	c.frame = c.picture
	pixels: [vcs.VIEW_MAX * vcs.WIDTH]u32
	h := vcs.render(&c, pixels[:], .NTSC)
	file: [dynamic]u8
	append(&file, fmt.tprintf("P6 %d %d 255\n", vcs.WIDTH, h))
	for p in pixels[:h * vcs.WIDTH] {append(&file, u8(p), u8(p >> 8), u8(p >> 16))}
	_ = os.write_entire_file(fmt.tprintf("%s/%s.ppm", folder, name), file[:])
}

check :: proc(what: string) {
	for n := 0; at("redo") > 0 || at("seek") > 0; n += 1 {
		if n > 8 {fail("still working after", what)}
		frame()
	}
	ok := at("mode") == 1 && at("count") == int(g.count) && at("nfound") == qp.found_count(&g)
	ok &&= (at("stuck") == 1) == (qp.free_squares(&g) == 0 && !qp.solved(&g))
	for s in 0 ..< 64 {
		ok &&= (at("cols", s / 8) == s % 8) == (qp.queen_at(&g, s) >= 0)
		ok &&= (at("reach", s / 8) >> uint(s % 8) & 1 == 1) == !qp.is_free(&g, s)
	}
	for f, i in g.found {ok &&= (at("found", i / 8) >> uint(i % 8) & 1 == 1) == bool(f)}
	if !ok {fail("DIFFERENT after", what, "count", at("count"), g.count, "found", at("nfound"), qp.found_count(&g), "queens", c.riot.ram[:8], "reach", c.riot.ram[8:16], "stuck", at("stuck"), "free", qp.free_squares(&g))}
	pushes += 1
}

// A sprite's pixel in the cartridge: line 0 at the top.
art :: proc(name: string, line, x: int) -> bool {
	return c.cart.rom[names[name] - 0xF000 + 16 - line] >> uint(7 - x) & 1 == 1
}

check_screen :: proc() {
	frame()
	frame()
	light, dark, white := names["LIGHT"], names["DARK"], names["QUEEN_COLOR"]
	if qp.solved(&g) {white = names["GOOD_COLOR"]}
	if first_line == 0 {
		for l in 40 ..< 110 {if int(c.picture[l][0]) == dark && int(c.picture[l + 3][16]) == light {first_line = l + 3; break}}
		// The top left square is light, but its first lines are the same as the marks of a dark one further down.
		fmt.println("the board starts on line", first_line)
	}
	hidden := at("hidden") != 0
	refused := !hidden && !qp.is_free(&g, cursor()) && qp.queen_at(&g, cursor()) < 0
	at_cursor := cursor() if !qp.solved(&g) else -1
	queens, marks: [64]bool
	for s in 0 ..< 64 {
		queens[s] = qp.queen_at(&g, s) >= 0
		marks[s] = !hidden && !qp.solved(&g) && !queens[s] && !qp.is_free(&g, s)
	}
	queen_art, cursor_art: [17][8]bool
	for l in 0 ..< 17 {
		for x in 0 ..< 8 {
			queen_art[l][x] = art("QUEEN", l, x)
			cursor_art[l][x] = art("REFUSED" if refused else "MARKER", l, x)
		}
	}
	bad := 0
	for y in -3 ..< 167 {
		r, l := y / 21, y %% 21
		for x in 0 ..< 160 {
			got := int(c.picture[first_line + y][x])
			want := dark
			if x >= 12 && x < 16 || x >= 144 && x < 148 {want = white} else if x >= 16 && x < 144 && y >= 0 && l < 17 {
				col, in_x := (x - 16) / 16, (x - 16) % 16
				sq := r * 8 + col
				lit := (r + col) % 2 == 0
				if marks[sq] && l >= 3 && l < 14 && in_x / 4 % 3 != 0 {lit = !lit}
				want = light if lit else dark
				if queens[sq] && in_x >= 4 && in_x < 12 && queen_art[l][in_x - 4] {want = white}
				if sq == at_cursor && cursor_art[l][in_x / 2] {want = white}
			}
			if got != want {
				if bad < 6 {fmt.println("SCREEN WRONG line", y, "clock", x, "is", got, "not", want)}
				bad += 1
			}
		}
	}
	if bad > 0 {fail(bad, "wrong pixels; queens", c.riot.ram[:8], "cursor", cursor())}
	screens += 1
}

// Takes the cursor there, over the edges when that is shorter.
go :: proc(to: int) {
	for n := 0; cursor() != to; n += 1 {
		if n > 8 {fail("the cursor does not get to", to)}
		dx, dy := (to % 8 - at("cx")) %% 8, (to / 8 - at("cy")) %% 8
		if dx != 0 {tap({.Right} if dx <= 4 else {.Left})} else {tap({.Down} if dy <= 4 else {.Up})}
	}
}

press :: proc(square: int) {
	go(square)
	was := g
	if qp.queen_at(&g, square) >= 0 {
		qp.pick_up(&g, square)
		lifts += 1
	} else if ok, _ := qp.put(&g, square); !ok {
		refusals += 1
	}
	tap({.Fire})
	if was.count == g.count {
		b := at("blame")
		if b > 7 || at("cols", b) > 7 || !qp.can_take(b * 8 + at("cols", b), square) {fail("nobody to blame at", square, "but", b)}
	}
	check("the button")
	stucks += at("stuck")
	if rand.int_max(5) == 0 && at("anger") == 0 {check_screen()}
}

sweep :: proc() {
	flick(.Reset)
	qp.clear_board(&g)
	check("Reset")
}

main :: proc() {
	want := strconv.parse_int(os.args[1]) or_else 1
	seed := strconv.parse_int(os.args[2]) or_else 1
	rand.reset(u64(seed))
	if len(os.args) > 3 {folder = os.args[3]}
	all = qp.all_ways()
	text, _ := os.read_entire_file("build/names.txt", context.allocator)
	for line in strings.split_lines(string(text)) {
		if parts := strings.fields(line); len(parts) == 2 {names[parts[0]] = strconv.parse_int(parts[1]) or_else 0}
	}
	rom, err := os.read_entire_file("build/queens-puzzle.a26", context.allocator)
	if err != nil || !vcs.cart_load(&c.cart, rom) {fail("no cartridge")}
	vcs.palette_init()
	vcs.power_on(&c)
	for _ in 0 ..< 10 + rand.int_max(60) {frame()}
	picture("title")
	tap({.Fire})
	check("the start")
	check_screen()
	picture("start")
	// A queen in every column of every row, and the cursor too
	for s in 0 ..< 64 {
		press(s)
		check_screen()
		sweep()
	}
	for _ in 0 ..< 120 {
		press(rand.int_max(64))
		if rand.int_max(12) == 0 {
			flick(.Select)
			for at("anger") > 0 {frame()}
			check_screen()
		}
	}
	for at("anger") > 0 {frame()}
	picture("wander")
	if at("hidden") != 0 {flick(.Select)}
	sweep()
	// Held, the stick repeats
	x := at("cx")
	for _ in 0 ..< 22 + 7 * 3 {frame({.Right})}
	frame()
	if (at("cx") - x) %% 8 < 3 {fail("a held stick went only", (at("cx") - x) %% 8)}

	order: [qp.WAYS]int
	for &o, i in order {o = i}
	rand.shuffle(order[:])
	for i in 0 ..< want {
		rows := [8]int{0, 1, 2, 3, 4, 5, 6, 7}
		rand.shuffle(rows[:])
		for r, n in rows {
			press(r * 8 + int(all[order[i]][r]))
			if i == 0 && n == 4 {
				check_screen()
				picture("middle")
			}
		}
		if at("fresh") != 1 {fail("a new way is not new")}
		check_screen()
		if i == 0 {picture("solved")}
		tap({.Fire})
		qp.clear_board(&g)
		check("the button after all eight")
	}
	// One found before
	for x, r in all[order[0]] {press(r * 8 + int(x))}
	if at("fresh") != 2 {fail("an old way is new")}
	again += 1
	sweep()
	// As if all but one were found
	last := order[want]
	for i in 0 ..< qp.WAYS {
		g.found[i] = i != last
		b := &c.riot.ram[names["found"] - 0x80 + i / 8]
		b^ = b^ | 1 << uint(i % 8) if i != last else b^ & ~(1 << uint(i % 8))
	}
	c.riot.ram[names["nfound"] - 0x80] = 91
	for x, r in all[last] {press(r * 8 + int(x))}
	if at("nfound") != 92 {fail("not all found:", at("nfound"))}
	check_screen()
	picture("last")
	tap({.Fire})
	if at("mode") != 2 {fail("no ending after the last way")}
	for _ in 0 ..< 10 {frame()}
	picture("ending")
	tap({.Fire})
	if at("mode") != 0 || at("nfound") != 0 || at("found", 5) != 0 {fail("the ending did not start over")}
	tap({.Fire})
	g = {}
	check("starting over")
	check_screen()
	fmt.println(pushes, "pushes,", refusals, "refused,", lifts, "picked up,", stucks, "stuck,", want + 1, "ways found,", screens, "screens; all agree")
	fmt.printfln("  frames not 262 lines: %d of %d; the stack went down to $%02X ($F7 is as low as it may go)", frames_bad, c.frames, int(low_sp) + 1)
	os.exit(1 if frames_bad > 0 || low_sp < 0xF6 else 0)
}
