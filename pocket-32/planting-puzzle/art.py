"""Planting Puzzle (Pocket 32): turns the ASCII art below into art.h.

Every picture here is drawn by hand for this game. Each character is one pixel and
names a colour slot in a 16-colour palette ("." means 0, the see-through colour).
Pocket 32 tiles are 8 x 8 pixels at 4 bits per pixel, so one tile row is one 32-bit
number with the leftmost pixel in the lowest 4 bits.

Run: python3 art.py   (the Makefile does this for you)
"""
from pathlib import Path

HEX = '.123456789ABCDEF'


def px(ch):
    return HEX.index(ch)


def tile8(rows):
    """8 rows of 8 characters -> eight 32-bit words."""
    assert len(rows) == 8 and all(len(r) == 8 for r in rows), rows
    words = []
    for r in rows:
        w = 0
        for x, ch in enumerate(r):
            w |= px(ch) << (4 * x)
        words.append(w)
    return words


def split16(rows):
    """A 16 x 16 picture -> its four 8 x 8 tiles: top-left, top-right, bottom-left, bottom-right."""
    assert len(rows) == 16 and all(len(r) == 16 for r in rows), rows
    out = []
    for ty in (0, 8):
        for tx in (0, 8):
            out += tile8([r[tx:tx + 8] for r in rows[ty:ty + 8]])
    return out


def pic(text):
    return text.split()


# ---------------------------------------------------------------------------
# Background colours (palette 0). Colour 0 also paints the top and bottom bands.
#  1-3 grass dark/mid/light   4-6 ditch water (the game rotates these to make it ripple)
#  7-8 leaf light/dark        9-A soil dark/light    B-C petals    D flower middle
#  E text cream               F hedge shadow
BG_PALETTE = [
    (5, 4, 3), (3, 9, 4), (6, 15, 6), (12, 21, 9),
    (3, 6, 14), (6, 11, 20), (14, 20, 27), (16, 27, 8), (7, 16, 4),
    (10, 6, 3), (17, 11, 6), (30, 14, 20), (31, 23, 27), (31, 27, 8),
    (30, 28, 21), (1, 5, 2),
]
# Sprite colours (sprite palette 0).
#  1 Kip's hull outline   2 gold   3 shine   4 eyes   5-6 seed   7 shadow   8 sparkle
OBJ_PALETTE = [
    (0, 0, 0), (14, 7, 1), (30, 21, 4), (31, 29, 16),
    (4, 2, 1), (15, 9, 4), (24, 16, 8), (0, 0, 0), (31, 31, 28),
] + [(0, 0, 0)] * 7


def grass(seed, tufts=False):
    """Grass with a scatter of light and dark blades, different for each seed."""
    rows = []
    for y in range(16):
        r = ''
        for x in range(16):
            v = (x * 7 + y * 13 + seed * 5) % 23
            r += '1' if v == 0 else '3' if v in (5, 11) else '2'
        rows.append(r)
    if tufts:
        for (x, y) in [(3, 9), (4, 8), (5, 9), (11, 4), (12, 3), (13, 4)]:
            rows[y] = rows[y][:x] + '3' + rows[y][x + 1:]
            rows[y + 1] = rows[y + 1][:x] + '1' + rows[y + 1][x + 1:]
    return rows


# Water: diagonal bands of the three water colours, so rotating them looks like flowing.
WATER = [''.join('456'[((x + y * 2) // 3) % 3] for x in range(16)) for y in range(16)]

# The leaf bridge lying across the ditch (water still shows at the top and bottom).
BRIDGE = WATER[:2] + pic('''
    .88888888888888.
    8777777777777778
    8777777777777778
    7777777777777777
    7777777777777777
    8888888888888888
    7777777777777777
    7777777777777777
    8777777777777778
    8777777777777778
    .88888888888888.
''') + WATER[13:]
BRIDGE = [''.join(w if c == '.' else c for c, w in zip(row, WATER[i])) for i, row in enumerate(BRIDGE)]

SOIL = [''.join('9A'[((x // 2) + (y % 4 == 0)) % 2] if y % 4 else '9' for x in range(16)) for y in range(16)]

FLOWER = pic('''
    .....BB..BB.....
    ....BCCBBCCB....
    ....BCCBBCCB....
    .BBB.BBDDBB.BBB.
    BCCCBBDDDDBBCCCB
    BCCCBDDDDDDBCCCB
    .BBBBDDDDDDBBBB.
    ....BBDDDDBB....
    ...BCCBDDBCCB...
    ...BCCB77BCCB...
    ....BB.77.BB....
    ......777.......
    ...88..77.......
    ....887788......
    ......77........
    ......77........
''')
FLOWER = [''.join(s if c == '.' else c for c, s in zip(row, SOIL[i])) for i, row in enumerate(FLOWER)]

# A wooden peg with a leaf rope tied round it: stand here and press B to pull the bridge.
PEG = pic('''
    ................
    ................
    ......9AA9......
    .....9AAAA9.....
    .....9AAAA9.....
    .....977779.....
    ....87888878....
    .....977779.....
    .....9AAAA9.....
    .....9AAAA9.....
    .....9AAAA9.....
    .....9AAAA9.....
    ......9999......
    ................
    ................
    ................
''')
_g = grass(3)
PEG = [''.join(g if c == '.' else c for c, g in zip(row, _g[i])) for i, row in enumerate(PEG)]

HEDGE = [''.join('F81'[((x * 3 + y * 5) ^ (x * y)) % 3] for x in range(16)) for y in range(16)]

# The order here is the metatile number used in main.c (enum Meta).
METATILES = [
    grass(0), grass(1, tufts=True), WATER, BRIDGE, SOIL, FLOWER, PEG, HEDGE,
]

# ---------------------------------------------------------------------------
# Sprites

KIP_A = pic('''
    ................
    ......1111......
    ....11222211....
    ...1223322221...
    ..122332222221..
    ..122322222221..
    .12222222222221.
    .12224222242221.
    .12224222242221.
    .12222222222221.
    .12222411422221.
    ..122224422221..
    ..122222222221..
    ...1122222211...
    .....111111.....
    ................
''')
# Second walking frame: Kip squashes down one pixel and gets a little wider.
KIP_B = pic('''
    ................
    ................
    ......1111......
    ...1112222111...
    ..122332222221..
    .12223322222221.
    .12223222222221.
    .12224222242221.
    .12224222242221.
    .12222222222221.
    .12222411422221.
    .12222244222221.
    ..122222222221..
    ...1122222211...
    .....111111.....
    ................
''')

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
# A soft shadow under Kip. The game draws it half see-through (colour blending).
SHADOW = pic('''
    ................
    ................
    ................
    ....77777777....
    ..777777777777..
    ...7777777777...
    ................
    ................
''')

# ---------------------------------------------------------------------------
# A tiny 3 x 5 letter set (the same shapes as the Pocket Color version, now in cream).
FONT = {
    'A': '010 101 111 101 101', 'B': '110 101 110 101 110', 'C': '111 100 100 100 111',
    'D': '110 101 101 101 110', 'E': '111 100 110 100 111', 'F': '111 100 110 100 100',
    'G': '111 100 101 101 111', 'H': '101 101 111 101 101', 'I': '111 010 010 010 111',
    'J': '001 001 001 101 111', 'K': '101 101 110 101 101', 'L': '100 100 100 100 111',
    'M': '101 111 111 101 101', 'N': '101 111 111 111 101', 'O': '111 101 101 101 111',
    'P': '110 101 110 100 100', 'Q': '111 101 101 111 001', 'R': '110 101 110 101 101',
    'S': '111 100 111 001 111', 'T': '111 010 010 010 010', 'U': '101 101 101 101 111',
    'V': '101 101 101 101 010', 'W': '101 101 111 111 101', 'X': '101 101 010 101 101',
    'Y': '101 101 010 010 010', 'Z': '111 001 010 100 111',
    '0': '111 101 101 101 111', '1': '010 110 010 010 111', '2': '111 001 111 100 111',
    '3': '111 001 011 001 111', '4': '101 101 111 001 001', '5': '111 100 111 001 111',
    '6': '111 100 111 101 111', '7': '111 001 010 010 010', '8': '111 101 111 101 111',
    '9': '111 101 111 001 111', '.': '000 000 000 000 010',
}
FONT_CHARS = ''.join(FONT)


def glyph(code):
    rows = ['........'] + ['..' + r.replace('0', '.').replace('1', 'E') + '...' for r in code.split()]
    return tile8(rows + ['........'] * 2)


def c_words(name, words):
    body = ',\n'.join('    ' + ', '.join(f'0x{w:08X}' for w in words[i:i + 8]) for i in range(0, len(words), 8))
    return f'static const u32 {name}[{len(words)}] = {{\n{body}\n}};\n'


def bgr(c):
    r, g, b = c
    return r | (g << 5) | (b << 10)


def main():
    bg_tiles = tile8(['........'] * 8)            # tile 0: empty
    for ch in FONT_CHARS:
        bg_tiles += glyph(FONT[ch])               # tiles 1..: letters
    meta_base = 1 + len(FONT_CHARS)
    for m in METATILES:
        bg_tiles += split16(m)                    # four tiles per 16 x 16 metatile

    obj = []
    obj += split16(KIP_A)                          # OBJ tiles 0-3
    obj += split16(KIP_B)                          # OBJ tiles 4-7
    obj += tile8(SEED)                             # OBJ tile 8
    obj += tile8(SPARKLE)                          # OBJ tile 9
    obj += tile8([r[:8] for r in SHADOW]) + tile8([r[8:] for r in SHADOW])  # 10-11

    out = ['// Made by art.py. Do not edit by hand.', '#pragma once', '']
    out.append(f'#define FONT_CHARS "{FONT_CHARS}"')
    out.append(f'#define META_BASE {meta_base}')
    out.append(f'#define OBJ_KIP_A 0\n#define OBJ_KIP_B 4\n#define OBJ_SEED 8\n#define OBJ_SPARKLE 9\n#define OBJ_SHADOW 10')
    out.append('')
    out.append(c_words('BgTiles', bg_tiles))
    out.append(c_words('ObjTiles', obj))
    for name, pal in (('BgPalette', BG_PALETTE), ('ObjPalette', OBJ_PALETTE)):
        assert len(pal) == 16
        out.append(f'static const u16 {name}[16] = {{ ' + ', '.join(f'0x{bgr(c):04X}' for c in pal) + ' };\n')
    Path('art.h').write_text('\n'.join(out))


if __name__ == '__main__':
    main()
