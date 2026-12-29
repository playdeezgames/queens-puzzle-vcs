# Queen's Puzzle for the VCS

[Queen's Puzzle of SPLORR!!](https://github.com/playdeezgames/queens-puzzle-of-splorr) on an Atari 2600: put eight queens on a chessboard so that none of them can take another. Made to run in the [VCS Emulator](https://github.com/playdeezgames/vcs-emulator); not tried on real hardware.

Play it: https://playdeezgames.github.io/queens-puzzle-vcs/

- **Joystick:** moves the cursor, round the edges too, and repeats when held. The button puts a queen down, or picks one up.
- **Select** hides or shows the marks on squares some queen can reach. **Reset** clears the board.
- **On screen:** queens on the board of 8, and ways found of 92. The first turns red when no square is left. With all eight down, the second is green for a new way and grey for one found before.
- **A refused square** has a different cursor, and the queen who can get there blinks.

## Build

Needs the `vcs-emulator` and `queens-puzzle-of-splorr` repos next to this one.

- `tools/build.py` makes `build/queens-puzzle.a26`: a plain 4K cartridge, about 2.5K used, with no extra RAM.
- `tools/test.sh [picture folder]` plays it in the emulator beside the original's rules, four games side by side. After every push it compares the queens, the squares they reach and the ways found; it checks every pixel of the board as it goes, with a queen and the cursor on every square, and that every frame is 262 lines. `WAYS=n` sets the ways each one finds.
- `tools/pages.sh` builds `docs/`, a page with the emulator and the cartridge already in it.

## How it works

- No two queens are ever in one row, so one sprite is all eight: it is moved between rows. The move is made at the very end of a line, which leaves no black comb at the left edge.
- The board is playfield, four blocks to a square. A square a queen can reach has its middle turned inside out, so nothing flickers.
- The 92 ways are kept as two bytes each: four of the eight rows are enough to tell them apart.
- `tools/fills.txt` holds the blank lines at the bottom of each screen. If one changes height, adjust it until the test finds no frame that is not 262 lines.

## Different from the original

- Ways found are forgotten when the power goes off (the web page saves the whole machine, so there they last). There is no picture of them.
- With all eight down, the button clears the board. The original lets ye pick one up and carry on.
- It has sounds. The original is silent.
