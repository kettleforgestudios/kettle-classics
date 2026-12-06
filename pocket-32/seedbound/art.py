"""Seedbound (Pocket 32): makes art.h (all pictures, colours and the level) and level.txt.

Everything here is original and drawn for this game. Small pictures are ASCII art: each
character is one pixel and names a colour in a 16-colour palette ('.' = 0 = see-through,
then 1-9 and a-f for 10-15). The three far-away background layers (sky, hills, foreground
grass) are painted by code into big pictures, then cut into 8 x 8 tiles; identical tiles are
stored only once.

Pocket 32 tiles are 8 x 8 pixels, 4 bits per pixel: one tile row is one 32-bit number with
the leftmost pixel in the lowest 4 bits.

Run: python3 art.py   (the Makefile does this for you)
"""
import math
import random
from pathlib import Path

import level

HEX = '.123456789abcdef'


def pic(text):
    rows = text.split()
    w = len(rows[0])
    assert all(len(r) == w for r in rows), rows
    return [[HEX.index(c) for c in r] for r in rows]


def tile_words(px, x0=0, y0=0):
    """The 8 x 8 block of a picture at (x0, y0) as eight 32-bit words."""
    out = []
    for y in range(8):
        w = 0
        for x in range(8):
            w |= px[y0 + y][x0 + x] << (4 * x)
        out.append(w)
    return tuple(out)


def tiles_of(px):
    """All 8 x 8 tiles of a picture, row by row (the order sprites need)."""
    return [tile_words(px, x, y) for y in range(0, len(px), 8) for x in range(0, len(px[0]), 8)]


def flip_h(px):
    return [list(reversed(r)) for r in px]


def rgb(r, g, b):
    """Colour in the Pocket 32's 5-bit-per-channel format (0-31 each)."""
    return r | (g << 5) | (b << 10)


# ---------------------------------------------------------------------------
# Palettes. The background has four 16-colour palettes, one per layer.
PAL_FRONT, PAL_GROUND, PAL_HILLS, PAL_SKY = range(4)
BG_PALETTES = [
    # 0: foreground grass. Colour 0 here is also the "backdrop" behind everything.
    [(9, 15, 29), (1, 4, 2), (2, 7, 3), (4, 11, 4)] + [(0, 0, 0)] * 12,
    # 1: the ground layer
    [(0, 0, 0), (6, 3, 2), (12, 7, 3), (17, 10, 5), (22, 15, 8), (5, 14, 4), (9, 21, 5), (16, 27, 8),
     (13, 8, 3), (22, 15, 7), (4, 15, 6), (12, 25, 8), (3, 8, 18), (6, 14, 24), (16, 24, 30), (31, 13, 5)],   # 15: ember orange (hot stones, flowers)
    # 2: hills
    [(0, 0, 0), (20, 19, 28), (17, 16, 25), (11, 12, 21), (15, 16, 25), (8, 9, 17)] + [(0, 0, 0)] * 10,
    # 3: sky
    [(0, 0, 0), (9, 15, 29), (12, 19, 30), (16, 23, 31), (21, 26, 31), (28, 28, 27),
     (31, 31, 31), (25, 27, 31), (20, 22, 29)] + [(0, 0, 0)] * 7,
]
OBJ_PALETTES = [
    # 0: Kip, seeds, sparkles, text
    [(0, 0, 0), (14, 7, 1), (30, 21, 4), (31, 29, 16), (4, 2, 1), (15, 9, 4), (24, 16, 8), (2, 4, 1),
     (31, 31, 28), (31, 30, 22), (3, 2, 6), (31, 5, 3), (31, 17, 2), (24, 25, 27)] + [(0, 0, 0)] * 2,
    # 1: beetles
    [(0, 0, 0), (3, 1, 6), (14, 4, 16), (21, 8, 22), (28, 18, 29), (6, 3, 8), (31, 31, 31)] + [(0, 0, 0)] * 9,
    # 2: the flower
    [(0, 0, 0), (8, 2, 6), (31, 10, 16), (31, 20, 24), (31, 26, 6), (24, 16, 2), (6, 18, 5), (12, 26, 8)]
    + [(0, 0, 0)] * 8,
]
# 3: Kip while he heats up. It starts as a copy of palette 0; main.c blends his body colours
# toward red every frame as the heat rises.
OBJ_PALETTES.append(list(OBJ_PALETTES[0]))

# ---------------------------------------------------------------------------
# Painted backgrounds. Each is a list of rows of colour numbers.


def blank(w, h):
    return [[0] * w for _ in range(h)]


BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def paint_sky():
    """Sky: a dithered gradient from deep blue down to a warm haze, with puffy clouds."""
    w, h = 256, 160
    px = blank(w, h)
    for y in range(h):
        t = min(y, 150) / 150 * 4          # 0..4 across the five sky colours
        for x in range(w):
            band = int(t + BAYER[y & 3][x & 3] / 16)
            px[y][x] = 1 + min(band, 4)

    def cloud(cx, cy, puffs):
        for (dx, dy, r) in puffs:
            for y in range(int(cy + dy - r) - 1, int(cy + dy + r) + 2):
                for xx in range(int(cx + dx - r) - 1, int(cx + dx + r) + 2):
                    d = math.hypot(xx - cx - dx, y - cy - dy)
                    if 0 <= y < h and d <= r:
                        x = xx % w
                        lower = (y - (cy + dy)) / r     # -1 top .. 1 bottom of this puff
                        c = 6 if lower < 0.1 else 7 if lower < 0.6 else 8
                        if px[y][x] < 6 or c < px[y][x]:
                            px[y][x] = c

    cloud(40, 30, [(-14, 3, 7), (-4, -2, 10), (9, 1, 8), (18, 5, 5)])
    cloud(150, 18, [(-20, 4, 6), (-9, -1, 10), (5, -3, 12), (19, 2, 8), (28, 6, 5)])
    cloud(214, 50, [(-8, 2, 5), (0, -1, 7), (9, 2, 5)])
    cloud(100, 62, [(-5, 1, 4), (2, -1, 5), (8, 2, 3)])
    return px


def paint_hills():
    """Two ridges of distant hills, the nearer one darker, with little pine trees on it."""
    w, h = 256, 160
    px = blank(w, h)
    tau = 2 * math.pi
    for x in range(w):
        far = 66 + 13 * math.sin(tau * 2 * x / w) + 6 * math.sin(tau * 5 * x / w + 1.3)
        near = 96 + 9 * math.sin(tau * 3 * x / w + 0.7) + 4 * math.sin(tau * 7 * x / w + 2.0)
        for y in range(h):
            if y >= near:
                px[y][x] = 4 if y < near + 1.5 else 3
            elif y >= far:
                px[y][x] = 2 if (y - far) > 10 and BAYER[y & 3][x & 3] < 6 else 1
    rnd = random.Random(7)
    for tx in range(4, w, 9):                          # pine trees along the near ridge
        tx += rnd.randint(-2, 2)
        base = int(96 + 9 * math.sin(tau * 3 * tx / w + 0.7) + 4 * math.sin(tau * 7 * tx / w + 2.0)) + 2
        hgt = rnd.randint(7, 12)
        for dy in range(hgt):
            half = dy * 3 // hgt
            for dx in range(-half, half + 1):
                px[base - hgt + dy][(tx + dx) % w] = 5
    return px


def paint_front():
    """Dark grass clumps along the bottom and a few hanging leaves at the top. This layer
    scrolls faster than the ground, so it feels closest to you."""
    w, h = 512, 160
    px = blank(w, h)
    rnd = random.Random(3)

    def blade(bx, height, lean):
        for i in range(height):
            t = i / height
            x = bx + lean * t * t
            width = 3 - 2 * t
            for dx in range(int(round(-width / 2)), int(round(width / 2)) + 1):
                xx = int(round(x + dx)) % w
                y = h - 1 - i
                px[y][xx] = 2 if dx == int(round(-width / 2)) and width > 1.2 else 1
            if i > 2:
                px[h - 1 - i][int(round(x - width / 2)) % w] = 3 if rnd.random() < 0.3 else px[h - 1 - i][int(round(x - width / 2)) % w]

    x = 6
    while x < w - 10:
        width = rnd.randint(14, 34)
        for b in range(width // 3):
            bx = x + rnd.randint(0, width)
            blade(bx, rnd.randint(8, 26), rnd.uniform(-7, 7))
        x += width + rnd.randint(36, 90)
    for y in range(h - 3, h):                          # a low strip of dark grass everywhere
        for xx in range(w):
            if y > h - 3 + (xx * 7 % 3) - 1:
                px[y][xx] = px[y][xx] or 1
    for hx in (80, 300, 430):                          # hanging leafy strands at the top
        length = rnd.randint(14, 22)
        for i in range(length):
            xx = hx + int(3 * math.sin(i / 3))
            for dx in (-1, 0):
                px[i][(xx + dx) % w] = 2
            if i % 4 == 2:
                for dx in range(-4, 4):
                    if abs(dx + 0.5) < 4 - abs(i % 8 - 4) * 0.5:
                        px[i][(xx + dx) % w] = 3 if dx < 0 else 2
    return px


# ---------------------------------------------------------------------------
# Ground tiles (8 x 8, palette 1). 1 outline, 2-4 dirt, 5-7 grass, 8-9 log, a-b leaf,
# c-e water, f petals.

GRASS = [pic('''
    .7....6.
    .67..66.
    67767667
    66666666
    56665665
    25552552
    32323223
    33433343
'''), pic('''
    ....7...
    6..67.7.
    66767767
    66666666
    65566566
    52255225
    23232323
    34333433
''')]
DIRT = [pic('''
    33333433
    34333333
    33332333
    33333333
    32333343
    33333333
    33433332
    23333333
'''), pic('''
    33333333
    33323333
    34333333
    33333343
    33333333
    33233333
    33333433
    33333333
'''), pic('''
    33333333
    33114333
    31444133
    33111333
    33333333
    33333323
    32333333
    33333333
''')]


def edged(px, left, right, from_row=0):
    """A copy of a ground tile with a dark outline down its left and/or right side."""
    out = [r[:] for r in px]
    for y in range(from_row, 8):
        if out[y][0] and left:
            out[y][0], out[y][1] = 1, 2
        if out[y][7] and right:
            out[y][7], out[y][6] = 1, 2
    return out


LOG_M = pic('''
    11111111
    99999999
    98999899
    88888888
    88988888
    11111111
    ........
    ........
''')
LOG_L = pic('''
    .1111111
    19999999
    19899989
    18888888
    18898888
    .1111111
    ........
    ........
''')
LOG_R = flip_h(LOG_L)
# A hot stone: a little heap of pebbles with glowing cracks. Kip heats up twice as fast on it.
HOT_STONE = pic('''
    ........
    ..1111..
    .134f31.
    13f43f31
    1344f431
    13f3343f
    2133f312
    22111122
''')
WATER = [[12 + ((x + y * 2) // 3) % 3 for x in range(8)] for y in range(8)]
WATER_TOP = [[0] * 8, [0] * 8, [14] * 8] + WATER[3:]
DECOS = [pic('''
    ........
    ........
    ........
    ..f.f...
    ...4....
    ..f.f...
    ...6....
    ...6....
'''), pic('''
    ........
    ........
    ........
    ........
    ........
    ..1111..
    .144431.
    14433331
'''), pic('''
    ........
    ........
    ........
    ........
    .6...7..
    .67.67..
    6767676.
    67676767
''')]

# ---------------------------------------------------------------------------
# Sprites

KIP_BODY = pic('''
    ................
    ......1111......
    ....11222211....
    ...1223322221...
    ..122332222221..
    ..122322222221..
    .12222222222221.
    .12222242224221.
    .12222242224221.
    .12222222222221.
    .12222224114221.
    ..122222244221..
    ...1122222211...
    .....111111.....
''')


def kip_frame(lift, legs):
    px = blank(16, 16)
    for y, row in enumerate(KIP_BODY):
        if 0 <= y - lift < 16:
            px[y - lift] = row[:]
    for y, row in enumerate(legs):
        for x, c in enumerate(row):
            if c:
                px[16 - len(legs) + y][x] = HEX.index('1')
    return px


def legs(*rows):
    return [[1 if c == '1' else 0 for c in r] for r in rows]


KIP_FRAMES = [
    kip_frame(0, legs('.....1....1.....', '....11....11....')),      # standing
    kip_frame(0, legs('....1......1....', '...11......11...')),      # running, legs apart
    kip_frame(1, legs('......1..1......', '.....11..11.....', '................')),  # legs passing
    kip_frame(1, legs('....11....11....', '................', '................')),  # jumping
]

BEETLE = [pic('''
    ................
    ................
    ................
    ................
    ......11111.....
    ....113333311...
    ...13443333331..
    ..1344333333311.
    ..13333333331661
    .122222222221611
    .12222222222111.
    ..111111111111..
    ...5...5...5....
    ..5...5...5.....
    ................
    ................
'''), pic('''
    ................
    ................
    ................
    ................
    ......11111.....
    ....113333311...
    ...13443333331..
    ..1344333333311.
    ..13333333331661
    .122222222221611
    .12222222222111.
    ..111111111111..
    ....5...5...5...
    .....5...5...5..
    ................
    ................
''')]
SQUASHED = pic('''
    ................
    ................
    ................
    ................
    ................
    ................
    ................
    ................
    ................
    ................
    ................
    ....11111111....
    ..113344333311..
    .12222222222221.
    ..111111111111..
    ................
''')

# Kip after he POPs: a fluffy piece of popcorn with his face in the middle.
POPCORN = pic('''
    ....5555..555...
    ...59995559995..
    ..5999999599995.
    .599959999999995
    .599999999999995
    559999999999995.
    5999994999499995
    5999994999499995
    .59999999999995.
    .59999941149995.
    599999994499995.
    5999999999999995
    .599955999599995
    ..5995..5995955.
    ...55....55..5..
    ................
''')
# Steam puffs and the pop burst.
PUFF = pic('''
    ........
    ..dd....
    .dddd.d.
    .ddddddd
    ..dddddd
    ...dddd.
    ........
    ........
''')


def heat_bar(level8):
    """The heat meter over Kip's head, 16 x 8, filled `level8` eighths (0-8).
    Yellow at the bottom of the scale, orange in the middle, red when nearly popping."""
    px = blank(16, 8)
    for x in range(1, 15):
        px[2][x] = px[5][x] = 4             # dark outline
    for y in (3, 4):
        px[y][0] = px[y][15] = 4
        for x in range(1, 15):
            filled = x - 1 < level8 * 14 // 8
            px[y][x] = (2 if x < 6 else 12 if x < 11 else 11) if filled else 10
    return px


SEED = pic('''
    ........
    ...11...
    ..1561..
    .156661.
    .155661.
    .155561.
    ..1111..
    ........
''')
SPARKLE = pic('''
    ...8....
    ...8....
    ..888...
    8888888.
    ..888...
    ...8....
    ...8....
    ........
''')
SHADOW = [[7 if (abs(x - 7.5) / 6.5) ** 2 + (abs(y - 4) / 1.6) ** 2 <= 1 else 0 for x in range(16)] for y in range(8)]


def flower(open_):
    """The goal flower, 16 x 32. Closed it's a bud; open it's a big bloom."""
    px = blank(16, 32)
    for y in range(14, 32):                 # stem
        px[y][7], px[y][8] = 6, 6 if y % 5 else 7
    for (ly, side) in ((20, -1), (25, 1)):  # leaves
        for dy in range(4):
            for dx in range(1, 6 - abs(dy - 1)):
                x = 7 + side * dx if side < 0 else 8 + dx
                px[ly + dy][x] = 7 if dy < 2 else 6
    cx, cy = 7.5, 8.5
    for y in range(17):
        for x in range(16):
            dx, dy = x - cx, y - cy
            r, a = math.hypot(dx, dy), math.atan2(dy, dx)
            if open_:
                edge = 6.2 + 1.4 * math.cos(8 * a)
                if r < 3.2:
                    px[y][x] = 5 if (x + y) % 2 and r > 2 else 4
                elif r < edge - 0.9:
                    px[y][x] = 3 if dx + dy < -2 else 2
                elif r < edge:
                    px[y][x] = 1
            else:
                if abs(dx) < 3.2 - max(0, -dy) * 0.4 and -4 < dy < 6:
                    px[y][x] = 1 if abs(dx) > 2.2 or dy < -3 else 3 if dx < 0 else 2
    return px


# A tiny 3 x 5 letter set, used small (8 x 8) and big (doubled, 8 x 16).
FONT = {
    'A': '010 101 111 101 101', 'B': '110 101 110 101 110', 'C': '111 100 100 100 111',
    'D': '110 101 101 101 110', 'E': '111 100 110 100 111', 'F': '111 100 110 100 100',
    'G': '111 100 101 101 111', 'H': '101 101 111 101 101', 'I': '111 010 010 010 111',
    'J': '001 001 001 101 111', 'K': '101 101 110 101 101', 'L': '100 100 100 100 111',
    'M': '101 111 111 101 101', 'N': '110 101 101 101 101', 'O': '111 101 101 101 111',
    'P': '110 101 110 100 100', 'Q': '111 101 101 111 001', 'R': '110 101 110 101 101',
    'S': '111 100 111 001 111', 'T': '111 010 010 010 010', 'U': '101 101 101 101 111',
    'V': '101 101 101 101 010', 'W': '101 101 111 111 101', 'X': '101 101 010 101 101',
    'Y': '101 101 010 010 010', 'Z': '111 001 010 100 111',
    '0': '111 101 101 101 111', '1': '010 110 010 010 111', '2': '111 001 111 100 111',
    '3': '111 001 011 001 111', '4': '101 101 111 001 001', '5': '111 100 111 001 111',
    '6': '111 100 111 101 111', '7': '111 001 010 010 010', '8': '111 101 111 101 111',
    '9': '111 101 111 001 111', '!': '010 010 010 000 010', '.': '000 000 000 000 010',
}
FONT_CHARS = ''.join(FONT)


def glyph(code, scale, w, h):
    """Cream letter with a dark shadow one pixel down and right, in a w x h picture."""
    px = blank(w, h)
    rows = code.split()
    for gy, row in enumerate(rows):
        for gx, c in enumerate(row):
            if c == '1':
                for sy in range(scale):
                    for sx in range(scale):
                        x, y = 1 + gx * scale + sx, 1 + gy * scale + sy
                        px[y][x] = 9
                        if px[y + 1][x + 1] == 0:
                            px[y + 1][x + 1] = 10
                        if y + 1 < h and px[y + 1][x] == 0:
                            px[y + 1][x] = 10
    return px


# ---------------------------------------------------------------------------
# Output


class TileSet:
    def __init__(self):
        self.tiles = [tuple([0] * 8)]          # tile 0: empty
        self.index = {self.tiles[0]: 0}

    def add(self, words):
        if words not in self.index:
            self.index[words] = len(self.tiles)
            self.tiles.append(words)
        return self.index[words]

    def add_picture_map(self, px, pal):
        """Cut a painted picture into tiles; return its map (rows of map entries)."""
        rows = []
        for ty in range(len(px) // 8):
            rows.append([self.add(tile_words(px, tx * 8, ty * 8)) | (pal << 12)
                         for tx in range(len(px[0]) // 8)])
        return rows


def c_array(ctype, name, values, per_line=12, fmt='0x{:08X}'):
    body = ',\n'.join('    ' + ', '.join(fmt.format(v) for v in values[i:i + per_line])
                      for i in range(0, len(values), per_line))
    return f'static const {ctype} {name}[{len(values)}] = {{\n{body}\n}};\n'


def main():
    out = ['// Made by art.py from art.py and level.py. Do not edit by hand.', '#pragma once', '']
    bg = TileSet()

    # Ground tiles, in the order main.c expects (see the G_ defines).
    ground = {}

    def put(name, px):
        # Ground tiles are always stored, even if a painted layer has an identical tile.
        ground[name] = len(bg.tiles)
        bg.tiles.append(tile_words(px))

    for i, g in enumerate(GRASS):
        for e in range(4):
            put(f'GRASS{i}_{e}', edged(g, e & 1, e & 2, from_row=3))
    for i, d in enumerate(DIRT):
        for e in range(4):
            put(f'DIRT{i}_{e}', edged(d, e & 1, e & 2))
    for name, px in [('LOG_L', LOG_L), ('LOG_M', LOG_M), ('LOG_R', LOG_R), ('HOT_STONE', HOT_STONE),
                     ('WATER', WATER),
                     ('WATER_TOP', WATER_TOP)] + [(f'DECO{i}', d) for i, d in enumerate(DECOS)]:
        put(name, px)
    for name, idx in ground.items():
        out.append(f'#define G_{name} {idx}')

    sky = bg.add_picture_map(paint_sky(), PAL_SKY)
    hills = bg.add_picture_map(paint_hills(), PAL_HILLS)
    front = bg.add_picture_map(paint_front(), PAL_FRONT)
    assert len(bg.tiles) <= 1024, len(bg.tiles)

    # Sprite tiles, in groups. Each define is the first tile of that picture.
    obj = [tuple([0] * 8)]
    defs = {}

    def sprite(name, px):
        defs[name] = len(obj)
        obj.extend(tiles_of(px))

    for i, f in enumerate(KIP_FRAMES):
        sprite(f'KIP{i}', f)
    sprite('BEETLE0', BEETLE[0])
    sprite('BEETLE1', BEETLE[1])
    sprite('SQUASHED', SQUASHED)
    sprite('POPCORN', POPCORN)
    sprite('PUFF', PUFF)
    for i in range(9):
        sprite(f'HEAT{i}', heat_bar(i))
    sprite('SEED', SEED)
    sprite('SPARKLE', SPARKLE)
    sprite('SHADOW', SHADOW)
    sprite('BUD', flower(False))
    sprite('BLOOM', flower(True))
    defs['FONT_SMALL'] = len(obj)
    for ch in FONT_CHARS:
        obj.extend(tiles_of(glyph(FONT[ch], 1, 8, 8)))
    defs['FONT_BIG'] = len(obj)
    for ch in FONT_CHARS:
        obj.extend(tiles_of(glyph(FONT[ch], 2, 8, 16)))
    for name, idx in defs.items():
        out.append(f'#define O_{name} {idx}')
    out.append(f'#define FONT_CHARS "{FONT_CHARS}"')
    out.append(f'#define BG_TILE_COUNT {len(bg.tiles)}')
    out.append('')

    flat = lambda tiles: [w for t in tiles for w in t]
    out.append(c_array('u32', 'BgTiles', flat(bg.tiles), 8))
    out.append(c_array('u32', 'ObjTiles', flat(obj), 8))
    for name, rows in (('SkyMap', sky), ('HillsMap', hills), ('FrontMap', front)):
        out.append(f'#define {name.upper()}_W {len(rows[0])}')
        out.append(c_array('u16', name, [v for r in rows for v in r], 16, '0x{:04X}'))
    out.append(c_array('u16', 'BgPalette', [rgb(*c) for p in BG_PALETTES for c in p], 16, '0x{:04X}'))
    out.append(c_array('u16', 'ObjPalette', [rgb(*c) for p in OBJ_PALETTES for c in p], 16, '0x{:04X}'))

    # The level
    out.append(f'#define LEVEL_W {level.W}\n#define LEVEL_H {level.H}')
    out.append(c_array('u8', 'LevelStart', [c for r in level.grid for c in r], 32, '{}'))
    out.append(f'#define SEED_COUNT {len(level.seeds)}')
    out.append(c_array('s16', 'SeedXY', [v for s in level.seeds for v in s], 16, '{}'))
    out.append(f'#define BEETLE_COUNT {len(level.beetles)}')
    out.append(c_array('s16', 'BeetleXY', [v for b in level.beetles for v in b], 16, '{}'))
    out.append(f'#define STONE_COUNT {len(level.stones)}')
    out.append(c_array('s16', 'StoneInfo', [v for s in level.stones for v in s], 16, '{}'))
    out.append(f'#define START_X {level.start[0]}\n#define START_Y {level.start[1]}')
    out.append(f'#define GOAL_X {level.goal[0]}\n#define GOAL_Y {level.goal[1]}')
    Path('art.h').write_text('\n'.join(out) + '\n')
    Path('level.txt').write_text(level.picture())
    print(f'art.h: {len(bg.tiles)} background tiles, {len(obj)} sprite tiles')


if __name__ == '__main__':
    main()
