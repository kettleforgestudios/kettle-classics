"""Kip's Parlor title screen picture, drawn in code (original art).

A cozy board-game parlor: striped wallpaper, the bold logo, Kip in a knitted
scarf, and a wooden game table with a checkerboard and a Four in a row board.
draw(blink_on) returns a 160x144 picture as rows of (r, g, b) colours, using
GBC colours (each channel 0-31). make_title.py turns it into tiles.
"""

def c5(r, g, b):
    """A GBC colour: red, green, blue, each 0-31."""
    return (r, g, b)

# --- the colours ---
DARK   = c5(4, 2, 1)
GOLD   = c5(31, 24, 6)
GOLDD  = c5(22, 13, 3)
GOLDL  = c5(31, 31, 20)
RED    = c5(27, 6, 4)
REDD   = c5(15, 2, 2)
CREAM  = c5(31, 28, 22)
PINK   = c5(31, 16, 12)
WALL   = c5(29, 24, 16)
STRIPE = c5(26, 20, 12)
WALLD  = c5(20, 13, 7)
WOODD  = c5(10, 5, 2)
WOOD   = c5(17, 9, 4)
WOODM  = c5(23, 13, 6)
WOODL  = c5(27, 18, 9)
ORANGE = c5(31, 18, 4)
GREEN  = c5(9, 17, 7)
GREENL = c5(15, 23, 10)
GREEND = c5(5, 10, 4)

W, H = 160, 144

# --- big letters for the logo: 5 x 7 dots each, blown up when drawn ---
BIG = {
    'K': ["X...X", "X..X.", "X.X..", "XX...", "X.X..", "X..X.", "X...X"],
    'I': ["XXX", ".X.", ".X.", ".X.", ".X.", ".X.", "XXX"],
    'P': ["XXXX.", "X...X", "X...X", "XXXX.", "X....", "X....", "X...."],
    "'": ["X", "X", ".", ".", ".", ".", "."],
    'S': [".XXXX", "X....", "X....", ".XXX.", "....X", "....X", "XXXX."],
    'A': [".XXX.", "XX.XX", "X...X", "X...X", "XXXXX", "X...X", "X...X"],
    'R': ["XXXX.", "X...X", "X...X", "XXXX.", "X.X..", "X..X.", "X...X"],
    'L': ["X....", "X....", "X....", "X....", "X....", "X....", "XXXXX"],
    'O': [".XXX.", "X...X", "X...X", "X...X", "X...X", "X...X", ".XXX."],
}
# --- small letters for PRESS START and the credit line: 5 x 5 dots ---
SMALL = {
    'P': ["XXXX.", "X...X", "XXXX.", "X....", "X...."],
    'R': ["XXXX.", "X...X", "XXXX.", "X..X.", "X...X"],
    'E': ["XXXXX", "X....", "XXXX.", "X....", "XXXXX"],
    'S': [".XXXX", "X....", ".XXX.", "....X", "XXXX."],
    'T': ["XXXXX", "..X..", "..X..", "..X..", "..X.."],
    'A': [".XXX.", "X...X", "XXXXX", "X...X", "X...X"],
    'K': ["X..X.", "X.X..", "XX...", "X.X..", "X..X."],
    'L': ["X....", "X....", "X....", "X....", "XXXXX"],
    'F': ["XXXXX", "X....", "XXXX.", "X....", "X...."],
    'O': [".XXX.", "X...X", "X...X", "X...X", ".XXX."],
    'G': [".XXXX", "X....", "X..XX", "X...X", ".XXX."],
    '2': ["XXXX.", "....X", ".XXX.", "X....", "XXXXX"],
    '0': [".XXX.", "X..XX", "X.X.X", "XX..X", ".XXX."],
    '6': [".XXX.", "X....", "XXXX.", "X...X", ".XXX."],
    ' ': ["....."] * 5,
}

# Kip, 32 x 24: a golden popcorn kernel in a knitted red scarf.
# D dark outline and face, G gold, L light gold (shine, scarf dots), R red.
# (Each 8x8 tile may only use 4 colours, and Kip stands on the dark wood
# panelling, so Kip's outline is that same dark wood colour.)
KIP = [
    "...........DDDDDDDDDD...........",
    ".........DDLLLLLLGGGGDD.........",
    "........DLLGGGGGGGGGGGGD........",
    ".......DLGGGGGGGGGGGGGGGD.......",
    "......DLGGGDDDGGGGGDDDGGGD......",
    "......DLGGDDLDGGGGDDLDGGGD......",
    ".....DLGGGDDDDGGGGDDDDGGGGD.....",
    ".....DLGGGGDDGGGGGGDDGGGGGD.....",
    ".....DGGGGGGGGGGGGGGGGGGGGD.....",
    ".....DGGRRGGGGGGGGGGGGGRRGD.....",
    ".....DGGGGGDGGGGGGGGDGGGGGD.....",
    ".....DGGGGGGDDDDDDDDGGGGGGD.....",
    "......DGGGGGGGDRRDGGGGGGGD......",
    "......DRRRRRRRRRRRRRRRRRRD......",
    ".....DRRLRRLRRLRRLRRLRRLRRD.....",
    ".....DRRRRRRRRRRRRRRRRRRRRD.....",
    "......DGGGGGGGGGGGGGRRRLRD......",
    ".......DGGGGGGGGGGGGRLRRD.......",
    ".......DGGGGGGGGGGGGRRRLD.......",
    "........DGGGGGGGGGGGDRRD........",
    ".........DGGGGGGGGGGGDD.........",
    "..........DDGGGGGGGDD...........",
    "............DDDDDDD.............",
]
KIP_COLOURS = {'D': WOODD, 'G': GOLD, 'L': GOLDL, 'R': RED}


def draw(blink_on):
    """The whole title screen. blink_on = show PRESS START (it blinks)."""
    px = [[WALL] * W for _ in range(H)]

    def put(x, y, c):
        if 0 <= x < W and 0 <= y < H:
            px[y][x] = c

    def rect(x0, y0, x1, y1, c):
        for y in range(y0, y1):
            for x in range(x0, x1):
                put(x, y, c)

    # Cream wallpaper with a small dotted pattern (kept clear of the logo, so
    # the logo's tiles stay within 4 colours), and a crown moulding on top.
    for y in range(12, 60, 8):
        for x in range(4 + (y // 8 % 2) * 8, W, 16):
            if not (20 <= x < 140 and 10 <= y < 66):
                put(x, y, WOODL); put(x + 1, y, WOODL); put(x, y + 1, WOODL); put(x + 1, y + 1, WOODL)
    rect(0, 0, W, 4, WOODD); rect(0, 4, W, 6, WOOD)

    # The logo: chunky letters with a dark outline and a drop shadow, and a
    # light top edge on each stroke.
    def logo(text, s, y0, fill, light, edge, gap):
        cells, total = [], 0
        for ch in text:
            rows = BIG[ch]
            dots = {(x * s + i, y * s + j) for y, r in enumerate(rows) for x, v in enumerate(r)
                    if v == 'X' for i in range(s) for j in range(s)}
            w = len(rows[0]) * s
            cells.append((dots, w)); total += w + gap
        x0 = (W - total + gap) // 2
        body = set()
        for dots, w in cells:
            body |= {(x0 + x, y0 + y) for x, y in dots}
            x0 += w + gap
        outline = {(x + a, y + b) for x, y in body for a in (-1, 0, 1) for b in (-1, 0, 1)}
        for x, y in outline:
            put(x + 1, y + 2, edge)           # shadow, down and to the right
            put(x, y, edge)
        for x, y in body:
            top = (x, y - 1) not in body or (x, y - 2) not in body
            put(x, y, light if top else fill)

    logo("KIP'S", 2, 14, GREEN, GREENL, WOODD, 3)
    logo("PARLOR", 3, 34, RED, ORANGE, WOODD, 3)

    # Chair rail, then dark wood panelling below it, with panel edges.
    rect(0, 60, W, 62, WOODL); rect(0, 62, W, 64, WOOD)
    rect(0, 64, W, 92, WOODD)
    rect(12, 68, 40, 69, WOOD)                 # one panel's frame, left of Kip
    rect(12, 68, 13, 88, WOOD); rect(39, 68, 40, 88, WOOD)

    # Kip.
    kx, ky = 64, 66
    for y, row in enumerate(KIP):
        for x, ch in enumerate(row):
            if ch in KIP_COLOURS:
                put(kx + x, ky + y, KIP_COLOURS[ch])

    # A Four in a row board standing on a little base on the table.
    bx, by = 112, 64
    rect(bx, by, bx + 40, by + 24, WOODM)
    discs = {(0, 3): RED, (1, 3): GOLD, (2, 3): RED, (1, 2): GOLD, (2, 2): RED,
             (2, 1): GOLD, (3, 3): GOLD, (3, 2): RED, (4, 3): RED}
    for hy in range(4):
        for hx in range(6):
            cx, cy = bx + 5 + hx * 6, by + 3 + hy * 6
            c = discs.get((hx, hy), WOODD)
            rect(cx - 2, cy - 1, cx + 2, cy + 2, c); rect(cx - 1, cy - 2, cx + 1, cy + 3, c)

    # The wooden game table.
    rect(0, 88, W, 92, WOODD)
    rect(bx - 2, 88, bx + 42, 92, WOOD)        # the board's base
    rect(0, 92, W, 104, WOODM)
    rect(0, 92, W, 93, WOODL)
    for x in (60, 84):
        rect(x, 98, x + 12, 99, WOODL)          # wood grain
    rect(0, 104, W, 108, WOOD); rect(0, 108, W, 112, WOODD)

    # A checkerboard lying on the table, leaning back a little, with pieces.
    for row in range(3):
        for col in range(6):
            x0, y0 = 10 + col * 7 - row, 94 + row * 3
            rect(x0, y0, x0 + 7, y0 + 3, RED if (row + col) % 2 else WOODD)

    def piece(cx, cy, face):
        for y in range(-1, 2):
            for x in range(-3, 3):
                if (x + 0.5) ** 2 / 9 + y * y / 3 <= 1:
                    put(cx + x, cy + y, face)

    piece(20, 98, GOLD)
    piece(34, 101, GOLD)
    piece(104, 100, RED)                       # a disc waiting its turn

    # The wooden floor.
    rect(0, 112, W, H, WOODD)
    for x in range(0, W, 20):
        rect(x, 112, x + 1, H, WOOD)

    def text(s, y, c, shadow=None):
        x0 = (W - (len(s) * 6 - 1)) // 2
        for i, ch in enumerate(s):
            for yy, r in enumerate(SMALL[ch]):
                for xx, v in enumerate(r):
                    if v == 'X':
                        if shadow:
                            put(x0 + i * 6 + xx + 1, y + yy + 1, shadow)
                        put(x0 + i * 6 + xx, y + yy, c)

    if blink_on:
        text("PRESS START", 118, CREAM, WOOD)
        for i in range(3):                     # little arrows either side
            rect(36 + i, 118 + i, 37 + i, 123 - i, CREAM)
            rect(123 - i, 118 + i, 124 - i, 123 - i, CREAM)
    text("KETTLE FORGE 2026", 134, WOODL)
    return px
