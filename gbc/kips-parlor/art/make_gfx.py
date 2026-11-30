"""Draws every tile Kip's Parlor uses and writes them as RGBDS source.

Run by the Makefile. Writes two files into src/:
  gfx.inc    the tile pictures (2 bits per pixel, 16 bytes per 8x8 tile)
  tiles.inc  a name for every tile number, plus a CHARMAP so asm strings
             like "YOUR MOVE" turn straight into tile numbers.

Every picture here is original Kettle Forge Studios art.
Colour numbers 0-3 pick a colour from the tile's palette (set per square in the
attribute map), so the same piece tile can be red or gold.
"""
from math import hypot
from pathlib import Path

tiles = []   # each entry: 8 strings of 8 digits ('0'-'3')
names = []   # (constant name, tile number)


def add(name, rows):
    assert len(rows) == 8 and all(len(r) == 8 for r in rows), name
    names.append((name, len(tiles)))
    tiles.append(rows)


def add_big(name, rows):
    """A 16x16 picture becomes 4 tiles: top-left, top-right, bottom-left, bottom-right."""
    assert len(rows) == 16 and all(len(r) == 16 for r in rows), name
    names.append((name, len(tiles)))
    for top in (0, 8):
        for left in (0, 8):
            tiles.append([r[left:left + 8] for r in rows[top:top + 8]])


# --- tile 0: blank (all colour 0). Also used for empty squares and spaces. ---
add('T_BLANK', ['00000000'] * 8)

# --- font: 5x7 capitals, digits and a little punctuation, drawn in colour 3 ---
FONT = {
    'A': '.###. #...# #...# ##### #...# #...# #...#',
    'B': '####. #...# #...# ####. #...# #...# ####.',
    'C': '.###. #...# #.... #.... #.... #...# .###.',
    'D': '####. #...# #...# #...# #...# #...# ####.',
    'E': '##### #.... #.... ####. #.... #.... #####',
    'F': '##### #.... #.... ####. #.... #.... #....',
    'G': '.###. #...# #.... #.### #...# #...# .####',
    'H': '#...# #...# #...# ##### #...# #...# #...#',
    'I': '.###. ..#.. ..#.. ..#.. ..#.. ..#.. .###.',
    'J': '..### ...#. ...#. ...#. ...#. #..#. .##..',
    'K': '#...# #..#. #.#.. ##... #.#.. #..#. #...#',
    'L': '#.... #.... #.... #.... #.... #.... #####',
    'M': '#...# ##.## #.#.# #.#.# #...# #...# #...#',
    'N': '#...# #...# ##..# #.#.# #..## #...# #...#',
    'O': '.###. #...# #...# #...# #...# #...# .###.',
    'P': '####. #...# #...# ####. #.... #.... #....',
    'Q': '.###. #...# #...# #...# #.#.# #..#. .##.#',
    'R': '####. #...# #...# ####. #.#.. #..#. #...#',
    'S': '.#### #.... #.... .###. ....# ....# ####.',
    'T': '##### ..#.. ..#.. ..#.. ..#.. ..#.. ..#..',
    'U': '#...# #...# #...# #...# #...# #...# .###.',
    'V': '#...# #...# #...# #...# #...# .#.#. ..#..',
    'W': '#...# #...# #...# #.#.# #.#.# #.#.# .#.#.',
    'X': '#...# #...# .#.#. ..#.. .#.#. #...# #...#',
    'Y': '#...# #...# .#.#. ..#.. ..#.. ..#.. ..#..',
    'Z': '##### ....# ...#. ..#.. .#... #.... #####',
    '0': '.###. #...# #..## #.#.# ##..# #...# .###.',
    '1': '..#.. .##.. ..#.. ..#.. ..#.. ..#.. .###.',
    '2': '.###. #...# ....# ...#. ..#.. .#... #####',
    '3': '####. ....# ....# .###. ....# ....# ####.',
    '4': '...#. ..##. .#.#. #..#. ##### ...#. ...#.',
    '5': '##### #.... ####. ....# ....# #...# .###.',
    '6': '.###. #.... #.... ####. #...# #...# .###.',
    '7': '##### ....# ...#. ..#.. .#... .#... .#...',
    '8': '.###. #...# #...# .###. #...# #...# .###.',
    '9': '.###. #...# #...# .#### ....# ....# .###.',
    '.': '..... ..... ..... ..... ..... .##.. .##..',
    ',': '..... ..... ..... ..... .##.. ..#.. .#...',
    '!': '..#.. ..#.. ..#.. ..#.. ..#.. ..... ..#..',
    '?': '.###. #...# ....# ...#. ..#.. ..... ..#..',
    '-': '..... ..... ..... .###. ..... ..... .....',
    ':': '..... .##.. .##.. ..... .##.. .##.. .....',
    "'": '..#.. ..#.. .#... ..... ..... ..... .....',
    '/': '....# ....# ...#. ..#.. .#... #.... #....',
    '>': '.#... ..#.. ...#. ....# ...#. ..#.. .#...',
    '(': '...#. ..#.. .#... .#... .#... ..#.. ...#.',
    ')': '.#... ..#.. ...#. ...#. ...#. ..#.. .#...',
    '&': '.##.. #..#. .##.. .#... #.#.# #..#. .##.#',
}
charmap = []
for ch, glyph in FONT.items():
    rows = ['0' + r.replace('#', '3').replace('.', '0') + '00' for r in glyph.split()]
    charmap.append((ch, len(tiles)))
    tiles.append(rows + ['00000000'])


# --- checkers pieces: 16x16 discs, colour 1 = body, 2 = rim and groove, 3 = crown ---
def disc(crown):
    crown_shape = [  # 8 wide x 5 tall, placed in the middle of the piece
        '#..##..#',
        '##.##.##',
        '########',
        '########',
        '.######.',
    ]
    rows = []
    for y in range(16):
        row = ''
        for x in range(16):
            d = hypot(x - 7.5, y - 7.5)
            c = '0'
            if d <= 7.3:
                c = '2' if d > 6.0 else '1'
                if 3.6 < d <= 4.5:
                    c = '2'          # the groove ring every checker has
            if crown and 4 <= x < 12 and 5 <= y < 10 and crown_shape[y - 5][x - 4] == '#':
                c = '3'
            row += c
        rows.append(row)
    return rows


add_big('T_MAN', disc(False))
add_big('T_KING', disc(True))

# --- Kip, the host: a golden popcorn kernel (1 = body, 2 = hull edge, 3 = face) ---
add_big('T_KIP', [
    '................',
    '......2222......',
    '....22111122....',
    '...2111111112...',
    '..211111111112..',
    '..211311113112..',
    '.21113111131112.',
    '.21111111111112.',
    '.21111111111112.',
    '.21131111113112.',
    '..211333333112..',
    '..211111111112..',
    '...2111111112...',
    '....21111112....',
    '.....222222.....',
    '.......22.......',
])
# Kip's picture uses '.' for colour 0: turn the dots into zeros.
for i in range(len(tiles) - 4, len(tiles)):
    tiles[i] = [r.replace('.', '0') for r in tiles[i]]

# --- cursor: one corner bracket; the game mirrors it for the other three corners ---
add('T_CURSOR', [
    '33333000',
    '33333000',
    '33000000',
    '33000000',
    '33000000',
    '00000000',
    '00000000',
    '00000000',
])


# --- Four in a row: an empty hole in the board (colour 2 = the hole's wooden rim) ---
def hole():
    rows = []
    for y in range(16):
        row = ''
        for x in range(16):
            d = hypot(x - 7.5, y - 7.5)
            row += '2' if 5.6 < d <= 7.3 else '0'
        rows.append(row)
    return rows


add_big('T_HOLE', hole())


# --- Reversi: a board cell with grid lines on its top and left edges (colour 2) ---
def with_grid(rows):
    out = []
    for y, r in enumerate(rows):
        out.append(''.join('2' if (y == 0 or x == 0) else ch for x, ch in enumerate(r)))
    return out


add_big('T_CELL', with_grid(['0' * 16] * 16))
add_big('T_DISC', with_grid(disc(False)))

# --- Dots and boxes: a dot, drawn lines (colour 1), and free lines as faint dashes (colour 2) ---
add('T_DOT', [
    '00000000',
    '00000000',
    '00033000',
    '00333300',
    '00333300',
    '00033000',
    '00000000',
    '00000000',
])
# Dots and boxes lines. A drawn line is thick and solid: colour 1 (the player's
# colour) with a darker edge (colour 2). A line nobody has drawn yet is only a
# faint guide: two small dots per tile in colour 3 (dark brown on the field).
add('T_HLINE', ['00000000'] * 2 + ['22222222', '11111111', '11111111', '22222222'] + ['00000000'] * 2)
add('T_VLINE', ['00211200'] * 8)
add('T_HDASH', ['00000000'] * 4 + ['00300300'] + ['00000000'] * 3)
add('T_VDASH', ['00000000', '00000000', '00003000', '00000000', '00000000', '00003000', '00000000', '00000000'])
# The bright bar that blinks over the free line under the Dots and boxes cursor
# (sprites: colour 0 is see-through, 1 is the cursor's pale yellow, 2 its gold).
add('T_HSEL', ['00000000', '22222222', '11111111', '11111111', '11111111', '11111111', '22222222', '00000000'])
add('T_VSEL', ['02111120'] * 8)


def encode(rows):
    """Game Boy tiles: each row is 2 bytes, low bits first, then high bits."""
    out = []
    for r in rows:
        lo = hi = 0
        for x, ch in enumerate(r):
            v = int(ch)
            lo |= (v & 1) << (7 - x)
            hi |= (v >> 1) << (7 - x)
        out += [lo, hi]
    return out


src = Path(__file__).resolve().parent.parent / 'src'
lines = ['; Made by art/make_gfx.py. Do not edit by hand.', 'Tiles::']
for t in tiles:
    lines.append('    db ' + ','.join(f'${b:02X}' for b in encode(t)))
lines.append('TilesEnd::')
(src / 'gfx.inc').write_text('\n'.join(lines) + '\n')

consts = ['; Made by art/make_gfx.py. Do not edit by hand.',
          'IF !DEF(TILES_INC)', 'DEF TILES_INC EQU 1', '']
consts += [f'DEF {n} EQU ${v:02X}' for n, v in names]
consts += ['', '; Text: each character becomes its tile number. Space is the blank tile.',
           'CHARMAP " ", $00']
consts += [f'CHARMAP "{c}", ${v:02X}' for c, v in charmap if c != '"']
consts += ['', 'DEF STR_END EQU $FF ; marks the end of a string', '', 'ENDC']
(src / 'tiles.inc').write_text('\n'.join(consts) + '\n')
print(len(tiles), 'tiles')
