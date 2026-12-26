#!/usr/bin/env python3
"""Builds build/queens-puzzle.a26 (4K) and build/names.txt. Uses the VCS Emulator's assembler."""
import math, pathlib, sys

HERE = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(HERE.parent / "vcs-emulator" / "tools"))
from asm import Assembler


def palette():
    """The emulator's NTSC colours (vcs/video.odin)."""
    out = []
    for i in range(128):
        hue, luma = i >> 3, i & 7
        y, u, v = .02 + luma * .13, 0, 0
        if hue:
            a = math.radians(180 - (hue - 1) * 26.2)
            y, u, v = .16 + luma * .105, .2 * math.cos(a), .2 * math.sin(a)
        elif not luma: y = 0
        out.append([min(1, max(0, c)) * 255 for c in (y + 1.14 * v, y - .395 * u - .581 * v, y + 2.032 * u)])
    return out


PALETTE = palette()
RESP = 51  # clocks between the wait before RESP0 and where the player comes out
def color(rgb):
    want = rgb >> 16, rgb >> 8 & 255, rgb & 255
    return 2 * min(range(8, 128), key=lambda i: sum((a - b) ** 2 for a, b in zip(PALETTE[i], want)))


# The colours of the original's page (queens-puzzle-of-splorr/web/index.html), as near as they come
WHITE, GREY = 14, 10
GOLD, GOOD, BAD, LIGHT, DARK = color(0xf2c14e), color(0x9cc48a), color(0xf0604c), color(0xb99868), color(0x523820)
NAMES = dict(QUEEN_COLOR=WHITE, LIGHT=LIGHT, DARK=DARK, TEXT_COLOR=WHITE, STUCK_COLOR=BAD, GOOD_COLOR=GOOD, FOUND_COLOR=GOLD,
             OLD_COLOR=GREY, CARD_TIME=22)

FONT = {
    "0": "### #.# #.# #.# ###", "1": ".#. ##. .#. .#. ###", "2": "### ..# ### #.. ###", "3": "### ..# .## ..# ###",
    "4": "#.# #.# ### ..# ..#", "5": "### #.. ### ..# ###", "6": "### #.. ### #.# ###", "7": "### ..# ..# .#. .#.",
    "8": "### #.# ### #.# ###", "9": "### #.# ### ..# ###", " ": "... ... ... ... ...",
    "A": ".#. #.# ### #.# #.#", "B": "##. #.# ##. #.# ##.", "C": "### #.. #.. #.. ###", "E": "### #.. ##. #.. ###",
    "F": "### #.. ##. #.. #..", "G": "### #.. #.# #.# ###", "H": "#.# #.# ### #.# #.#", "I": "### .#. .#. .#. ###",
    "J": "..# ..# ..# #.# ###", "K": "#.# #.# ##. #.# #.#", "L": "#.. #.. #.. #.. ###", "N": "##. #.# #.# #.# #.#",
    "O": "### #.# #.# #.# ###", "P": "### #.# ### #.. #..", "R": "### #.# ##. #.# #.#", "S": "### #.. ### ..# ###",
    "T": "### .#. .#. .#. .#.", "U": "#.# #.# #.# #.# ###", "W": "#.# #.# #.# ### #.#", "Y": "#.# #.# .#. .#. .#.",
    "Q": "### #.# #.# ### ..#", "Z": "### ..# .#. #.. ###",
    "D": "##. #.# #.# #.# ##.", "'": ".#. .#. ... ... ...", "/": "..# ..# .#. #.. #.."}

ORDER = "0123456789 " + "".join(sorted(k for k in FONT if k.isalpha())) + "'/"
code = ORDER.index

# frames, voice << 4 | volume, pitch. The original is silent.
SFX = {"LOOK": [(1, 0x43, 9)],
       "PUT": [(2, 0xC9, 9), (3, 0x00, 0), (2, 0xC6, 11)],
       "NO": [(4, 0x77, 20), (2, 0x00, 0), (6, 0x77, 24)],
       "BACK": [(2, 0xC6, 14), (2, 0xC5, 18)],
       "STUCK": [(8, 0xC9, 19), (8, 0xC8, 23), (14, 0xC7, 31)],
       "AGAIN": [(7, 0x48, 19), (7, 0x47, 23), (12, 0x46, 23)],
       "FINISHED": [(7, 0x48, 29), (7, 0x48, 23), (7, 0x48, 19), (12, 0x49, 14), (5, 0x47, 19), (16, 0x49, 14), (8, 0x44, 14)]}


def cards():
    """lines to a row, fade, left colour, right colour, ten characters"""
    def card(tall, fade, left, right, text):
        return [str(tall), str(fade & 255), str(left), str(right)] + [str(code(c)) for c in text.ljust(10)]
    prompt = card(2, 0, GREY, GREY, "PRESS FIRE")
    # The first 8 colours of a hue go from dark to light, so a fade of -2 darkens each row of the letters.
    title = (card(6, -2, GOLD | 14, GOLD | 14, " QUEEN'S") + card(6, -2, GOLD | 14, GOLD | 14, "  PUZZLE")
             + prompt + ["0", "TITLE_FILL"])
    over = card(5, 0, GOOD, GOOD, "THAT'S ALL") + card(5, 0, GOLD, GOLD, "    92") + prompt + ["0", "OVER_FILL"]
    return title, over


def table(name, values):
    values = list(values)
    return f"{name}:\n" + "".join("\t.byte " + ", ".join(map(str, values[i:i + 16])) + "\n" for i in range(0, len(values), 16))


QUEEN = """
........
........
........
...##...
...##...
........
#..##..#
#..##..#
##.##.##
########
########
.######.
..####..
.######.
........
........
........"""
MARKER = """
###..###
#......#
#......#
#......#
........
........
........
........
........
........
........
........
........
#......#
#......#
#......#
###..###"""

REFUSED = """
#......#
.#....#.
........
........
........
........
........
........
........
........
........
........
........
........
........
.#....#.
#......#"""


def ways():
    """All 92, a queen's column for each row, in the order of the original's all_ways"""
    done = []
    def go(w):
        if len(w) == 8: done.append(w)
        for x in range(8):
            if len(w) < 8 and all(a != x and abs(a - x) != len(w) - y for y, a in enumerate(w)): go(w + [x])
    go([])
    return done


def shape(name, art):
    """17 lines of a sprite, the bottom one first"""
    return table(name, [sum((c == "#") << 7 - i for i, c in enumerate(line)) for line in art.split()[::-1]])


def tables():
    title, over = cards()
    sounds, starts = [0], {}
    for name, notes in SFX.items():
        starts["SFX_" + name] = len(sounds)
        for n, v, f in notes: sounds += [n, v, f]
        sounds.append(0)
    names = starts | dict(SPACE=code(" "), GLYPHS=len(ORDER), TITLE_CARD=1, SLASH=code("/"), OVER_CARD=1 + len(title))
    out = table("SFX", sounds) + table("CARDS", ["0"] + title + over)
    bits = lambda c, r: [int(p == "#") for p in FONT[c].split()[r]]
    normal = lambda b: b[0] * 4 + b[1] * 2 + b[2]
    back = lambda b: b[0] * 2 + b[1] * 4 + b[2] * 8
    out += table("FONT", [normal(bits(c, r)) * 17 for r in range(5) for c in ORDER])
    out += table("FONT_BACK", [back(bits(c, r)) * 17 for r in range(5) for c in ORDER])
    # Rows 0 and 1, and rows 6 and 7, tell every way from the others.
    keys = [(w[0] | w[1] << 4, w[6] | w[7] << 4) for w in ways()]
    assert len(set(keys)) == 92
    out += table("WAY1", [a for a, _ in keys]) + table("WAY2", [b for _, b in keys])
    # Where RESP0 puts a queen, after `coarse` turns of the wait, and how far left HMOVE then has to take her
    spots = []
    for col in range(8):
        x = 20 + 16 * col
        turns = -(-(x + RESP) // 15)
        spots.append((turns, 15 * turns - RESP - x))
    out += table("COARSE", [t for t, _ in spots]) + table("FINE", [(m ^ 8) << 4 for _, m in spots])
    # One page, so that no read takes an extra cycle.
    data, out = out, ".org $FE00\n"
    out += shape("QUEEN", QUEEN) + shape("MARKER", MARKER) + shape("REFUSED", REFUSED) + table("BLANK", [0] * 17)
    # A row's playfield, for even rows and odd ones: PF1, PF2, PF0, PF1, PF2. The top left square is light.
    for i, pair in enumerate([(0xF0, 0x0F), (0x0F, 0xF0), (0xF0, 0x00), (0x0F, 0xF0), (0x00, 0x0F)]): out += table(f"CHECK{i + 1}", pair)
    # The marks of two squares, the left one in bit 0
    out += table("NORMAL", [0x00, 0x60, 0x06, 0x66]) + table("BACK", [0x00, 0x06, 0x60, 0x66])
    out += table("BIT", [1 << i for i in range(8)])
    return names, data, out


def build_text():
    """One row of ten characters into the six playfield bytes."""
    out = ""
    for half in range(2):
        a = [f"ch+{half * 5 + i}" for i in range(5)]
        t = [f"tb+{half * 15 + i * 5}" for i in range(3)]
        out += f"\tldy {a[0]}\n\tlda (fr),y\n\tand #$F0\n\tsta {t[0]},x\n"
        for font, high, low, to in ("fn", a[1], a[2], t[1]), ("fr", a[4], a[3], t[2]):
            out += (f"\tldy {high}\n\tlda ({font}),y\n\tand #$F0\n\tsta tmp\n"
                    f"\tldy {low}\n\tlda ({font}),y\n\tand #$0F\n\tora tmp\n\tsta {to},x\n")
    return out


def main():
    names, data, page = tables()
    fills = {k: int(v) for k, v in (l.split() for l in open(HERE / "tools/fills.txt"))}
    text = "".join(f"{k} = {v}\n" for k, v in (NAMES | names | fills).items()) + (HERE / "src/cart.asm").read_text()
    text = text.replace(";BUILD\n", build_text()).replace(";DATA\n", data).replace(";TABLES\n", page)
    a = Assembler(text)
    image = a.run()
    if min(image) < 0xF000 or max(image) > 0xFFFF: sys.exit("outside the cartridge")
    (HERE / "build").mkdir(exist_ok=True)
    (HERE / "build/queens-puzzle.a26").write_bytes(bytes(image.get(i, 0xFF) for i in range(0xF000, 0x10000)))
    (HERE / "build/names.txt").write_text("".join(f"{k} {v}\n" for k, v in a.names.items()))
    print(len(image), "of 4096 bytes used")


main()
