#!/usr/bin/env python3
"""Turns Kernel Drop's ASCII pixel art into RGBDS tile data.

Run:  python3 art/make_gfx.py     (writes src/gfx.asm and src/charmap.inc)
Colours: '.'=0 (lightest) '-'=1 '+'=2 '#'=3 (darkest). Sprites: colour 0 is see-through.
All art here is original Kettle Forge Studios art.
"""
import os

FONT = {
'A':[".####..","##..##.","##..##.","######.","##..##.","##..##.","##..##."],
'C':[".####..","##..##.","##.....","##.....","##.....","##..##.",".####.."],
'D':["#####..","##..##.","##..##.","##..##.","##..##.","##..##.","#####.."],
'E':["######.","##.....","##.....","#####..","##.....","##.....","######."],
'I':["######.","..##...","..##...","..##...","..##...","..##...","######."],
'K':["##..##.","##.##..","####...","###....","####...","##.##..","##..##."],
'L':["##.....","##.....","##.....","##.....","##.....","##.....","######."],
'N':["##..##.","###.##.","######.","######.","##.###.","##..##.","##..##."],
'O':[".####..","##..##.","##..##.","##..##.","##..##.","##..##.",".####.."],
'P':["#####..","##..##.","##..##.","#####..","##.....","##.....","##....."],
'R':["#####..","##..##.","##..##.","#####..","####...","##.##..","##..##."],
'S':[".####..","##..##.","##.....",".####..","....##.","##..##.",".####.."],
'T':["######.","..##...","..##...","..##...","..##...","..##...","..##..."],
'G':[".####..","##..##.","##.....","##.###.","##..##.","##..##.",".#####."],
'Y':["##..##.","##..##.","##..##.",".####..","..##...","..##...","..##..."],
'0':[".####..","##..##.","##.###.","######.","###.##.","##..##.",".####.."],
'1':["..##...",".###...","..##...","..##...","..##...","..##...","######."],
'2':[".####..","##..##.","....##.","...##..","..##...",".##....","######."],
'3':[".####..","##..##.","....##.","..###..","....##.","##..##.",".####.."],
'4':["...###.","..####.",".##.##.","##..##.","######.","....##.","....##."],
'5':["######.","##.....","#####..","....##.","....##.","##..##.",".####.."],
'6':[".####..","##.....","##.....","#####..","##..##.","##..##.",".####.."],
'7':["######.","....##.","...##..","..##...",".##....",".##....",".##...."],
'8':[".####..","##..##.","##..##.",".####..","##..##.","##..##.",".####.."],
'9':[".####..","##..##.","##..##.",".#####.","....##.","....##.",".####.."],
'U':["##..##.","##..##.","##..##.","##..##.","##..##.","##..##.",".####.."],
'B':["#####..","##..##.","##..##.","#####..","##..##.","##..##.","#####.."],
'F':["######.","##.....","##.....","#####..","##.....","##.....","##....."],
'H':["##..##.","##..##.","##..##.","######.","##..##.","##..##.","##..##."],
'J':["....##.","....##.","....##.","....##.","##..##.","##..##.",".####.."],
'M':["##...##","###.###","#######","##.#.##","##...##","##...##","##...##"],
'Q':[".####..","##..##.","##..##.","##..##.","##.###.","##..##.",".###.#."],
'V':["##..##.","##..##.","##..##.","##..##.","##..##.",".####..","..##..."],
'W':["##...##","##...##","##...##","##.#.##","#######","###.###","##...##"],
'X':["##..##.","##..##.",".####..","..##...",".####..","##..##.","##..##."],
'Z':["######.","....##.","...##..","..##...",".##....","##.....","######."],
'!':["..##...","..##...","..##...","..##...","..##...",".......","..##..."],
'>':[".##....","..##...","...##..","....##.","...##..","..##...",".##...."],
'<':["....##.","...##..","..##...",".##....","..##...","...##..","....##."],
'/':[".....##","....##.","...##..","..##...",".##....","##.....","......."],
'-':[".......",".......",".......","######.",".......",".......","......."],
':':[".......","..##...","..##...",".......","..##...","..##...","......."],
'+':[".......","..##...","..##...","######.","..##...","..##...","......."],
'.':[".......",".......",".......",".......",".......","..##...","..##..."],
}

# 16x16 pictures, cut into four 8x8 tiles (top-left, top-right, bottom-left, bottom-right).
KIP = [
"......####......",
"....##++++##....",
"...#+------+#...",
"..#+--------+#..",
"..#+-##--##-+#..",
".#+--##--##--+#.",
".#+----------+#.",
".#++--#--#--++#.",
".#++---##---++#.",
"..#++-------+#..",
"..#+++----+++#..",
"...#++++++++#...",
"....#++++++#....",
".....##++##.....",
".......##.......",
"................",
]
CLOUD = [
"................",
"................",
".....####.......",
"....#----#.##...",
"..###-----#--#..",
".#----------#-#.",
"#--------------#",
"#--------------#",
"#-------------+#",
".#++--------++#.",
"..##++++++++##..",
"....########....",
"................",
"................",
"................",
"................",
]
DROP = [
"...#....",
"...#....",
"..#-#...",
"..#-#...",
".#---#..",
".#--+#..",
"..###...",
"........",
]
SOIL_TOP = [
"+.+..+.+",
"++++++++",
"#+#+##+#",
"########",
"#+######",
"####+###",
"##+#####",
"######+#",
]
SOIL = [
"########",
"###+####",
"########",
"#####+##",
"#+######",
"########",
"######+#",
"##+#####",
]

SPROUT = [
"..#..#..",
".#-#.#-#",
".#--#--#",
"..#-#-#.",
"....#...",
"...##...",
"..#-+#..",
"...##...",
]
BLOCK = ["########"] * 8

# Background picture: the sun (16x16), shown in the top-right corner.
SUN = [
".......#........",
"..#....#....#...",
"...#.......#....",
".....#####......",
"....#-----#.....",
"...#-------#....",
"#..#-------#..#.",
"...#-------#....",
"....#-----#.....",
".....#####......",
"...#.......#....",
"..#....#....#...",
".......#........",
"................",
"................",
"................",
]
# The bug (16x16 sprite, two wing positions): a little round beetle that flies in
# and chews the stem. Faces right (head on the right); flipped to face left.
BUG_UP = [
"................",
"................",
"....##..##......",
"...#--##--#.....",
"...#---#--#.....",
"....#--#-#......",
".....######..#..",
"....#+#++#+#.#..",
"...#++++++++##..",
"...#+#++#+#+#-#.",
"...#++++++++###.",
"....#+#++#+##...",
".....######.....",
"....#..#..#.....",
"...#..#..#......",
"................",
]
BUG_DOWN = [
"................",
"................",
"................",
"................",
"................",
"..###....###.#..",
".#---#######.#..",
".#--#+#++#+#.#..",
"..##++++++++##..",
"...#+#++#+#+#-#.",
"...#++++++++###.",
"....#+#++#+##...",
".....######.....",
"....#..#..#.....",
"...#..#..#......",
"................",
]

# A piece of plant falling after a bug chewed through the stem (8x8 sprite).
PIECE = [
"...#....",
"..#-#...",
".#--#...",
"#--##.#.",
".##..##.",
"....#+..",
"...#+...",
"........",
]
# Kip's corn: the ear that grows at the top of the stalk in the last Story stage.
EAR = [
"..####..",
".#-+-+#.",
".#+-+-#.",
"##-+-+##",
"#-#+-#-#",
"#--#-#-#",
".#-#+#-.",
"..#.#...",
]

# Sky decorations (background): a faint puff of cloud (2 tiles) and the dotted
# goal line. The plant can grow through them (they count as empty sky).
PUFF_L = ["........", "........", "....--..", "..-----.", ".-------", "........", "........", "........"]
PUFF_R = ["........", "........", "........", "--......", "----....", "........", "........", "........"]
GOAL = ["........", "........", "........", "........", "+.+.+.+.", "........", "........", "........"]

# --- The plant (background tiles) ------------------------------------------------
# Each stem tile joins the middle of the tile to some of its 4 edges. The joins
# are 4 bits: 1 = up, 2 = down, 4 = left, 8 = right (same as PLANT_xxx in main.asm).
# 16 plain stems, then the same 16 with a leaf on a free side.
LEAF_L = ["........", "..#.....", ".#-#....", "#--#....", "#-#.....", ".#......", "........", "........"]
LEAF_R = ["........", "........", "........", "......#.", ".....#-#", ".....#--#"[:8], "......#-", ".......#"]

def overlay(base, art):
    rows = [list(r) for r in base]
    for y, line in enumerate(art):
        for x, ch in enumerate(line):
            if ch != '.' and rows[y][x] == '.':
                rows[y][x] = ch
    return ["".join(r) for r in rows]

def stem(mask, leaf=False):
    # The stem is 2 pixels thick (columns / rows 3-4).
    g = [["."] * 8 for _ in range(8)]
    on = set((x, y) for x in range(3, 5) for y in range(3, 5))     # the middle knot
    if mask & 1: on |= set((x, y) for x in range(3, 5) for y in range(0, 3))
    if mask & 2: on |= set((x, y) for x in range(3, 5) for y in range(5, 8))
    if mask & 4: on |= set((x, y) for x in range(0, 3) for y in range(3, 5))
    if mask & 8: on |= set((x, y) for x in range(5, 8) for y in range(3, 5))
    for (x, y) in on:
        # Dark on one side, a little lighter on the other: up/down parts are
        # dark on the left, left/right parts dark along the bottom.
        if x in (3, 4):
            g[y][x] = "#" if x == 3 else "+"
        else:
            g[y][x] = "#" if y == 4 else "+"
    rows = ["".join(r) for r in g]
    if leaf:
        if not mask & 4:
            rows = overlay(rows, LEAF_L)
        if not mask & 8:
            rows = overlay(rows, LEAF_R)
    return rows

# Buds: the growing tips. 3 looks (fine, thirsty, wilted) x 3 joins (down, left, right).
BUD_FINE = ["..###...", ".#---#..", "#--+--#.", "#-+-+-#.", ".#---#..", "..###..."]
BUD_THIRSTY = ["........", "........", ".####...", "#++++#..", "#+++#...", ".###...."]
BUD_WILTED = ["........", "........", "........", "##......", "#+##....", ".##.###."]

def bud(look, join):
    base = stem({0: 2, 1: 4, 2: 8}[join])
    art = (BUD_FINE, BUD_THIRSTY, BUD_WILTED)[look]
    rows = [list(r) for r in base]
    for y, line in enumerate(art):
        for x, ch in enumerate(line):
            if ch != '.':
                rows[y][x] = ch
    return ["".join(r) for r in rows]

# The tip view (Select) shows a little water gauge next to each growing tip.
# Its ticks mark "enough to grow" (levels 4-7 = water 32 and up, GROW_AT in main.asm).
ZONES = [(4, 7)]


def gauge(level, zone=(3, 5)):
    # A little tube: walls at columns 2 and 5, water fills from the bottom.
    # Ticks on the right (column 6) mark the 'just right' zone (levels 3-5).
    rows = []
    for r in range(8):
        filled = (7 - r) < level
        inside = "--" if filled else ".."
        # Row r is the top of the water at level 8 - r, so the zone's ticks
        # sit on rows 8-(high+1) .. 8-(low+1).
        low, high = zone
        tick = "+" if 7 - high <= r <= 7 - low else "."
        rows.append(".." + "#" + inside + "#" + tick + ".")
    return rows

COL = {'.':'0', '-':'1', '+':'2', '#':'3'}


def row(text):
    return "`" + "".join(COL[c] for c in text.ljust(8, '.'))


def tile(lines, out, label):
    out.append(f"    ; {label}")
    for r in (lines + ["........"] * 8)[:8]:
        out.append("    dw " + row(r))


def big(lines, out, name):
    parts = [("top-left", 0, 0), ("top-right", 0, 8), ("bottom-left", 8, 0), ("bottom-right", 8, 8)]
    for label, y, x in parts:
        tile([l[x:x + 8] for l in lines[y:y + 8]], out, f"{name} {label}")


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    src = os.path.join(here, "..", "src")
    order = "".join(sorted(FONT))
    out = ["; GENERATED by art/make_gfx.py - edit the art there, then re-run it.",
           "; Original Kettle Forge Studios pixel art (font, Kip, cloud, water, soil, plant, sun, bug).",
           "", 'SECTION "Graphics", ROM0', "", "Tiles::", "    ; tile 0: blank", "    ds 16, 0"]
    for ch in order:
        tile(FONT[ch], out, f"letter {ch}")
    n = len(order) + 1
    consts = {}
    consts["TILE_KIP"] = n;      big(KIP, out, "Kip");      n += 4
    consts["TILE_CLOUD"] = n;    big(CLOUD, out, "cloud");  n += 4
    consts["TILE_DROP"] = n;     tile(DROP, out, "water drop");  n += 1
    consts["TILE_SOIL_TOP"] = n; tile(SOIL_TOP, out, "soil surface"); n += 1
    consts["TILE_SOIL"] = n;     tile(SOIL, out, "soil");   n += 1
    consts["TILE_SPROUT"] = n;   tile(SPROUT, out, "sprout (ending)"); n += 1
    # Water gauges for the tip view: 8 levels.
    consts["TILE_GAUGE"] = n
    for t, zone in enumerate(ZONES):
        for level in range(8):
            tile(gauge(level, zone), out, f"water gauge, level {level}"); n += 1
    consts["TILE_SUN"] = n;      big(SUN, out, "sun");       n += 4
    consts["TILE_BUG"] = n;      big(BUG_UP, out, "bug wings up"); n += 4
    big(BUG_DOWN, out, "bug wings down"); n += 4
    consts["TILE_PIECE"] = n;    tile(PIECE, out, "falling piece of plant"); n += 1
    consts["TILE_EAR"] = n;      tile(EAR, out, "Kip's corn"); n += 1
    consts["TILE_PUFF"] = n;     tile(PUFF_L, out, "sky puff, left"); n += 1
    tile(PUFF_R, out, "sky puff, right"); n += 1
    consts["TILE_GOAL"] = n;     tile(GOAL, out, "goal line"); n += 1
    consts["TILE_STEM"] = n
    for leaf in (False, True):
        for mask in range(16):
            tile(stem(mask, leaf), out, f"stem, joins {mask}" + (", leaf" if leaf else "")); n += 1
    consts["TILE_BUD"] = n
    for look, lname in enumerate(("fine", "thirsty", "wilted")):
        for join, jname in enumerate(("down", "left", "right")):
            tile(bud(look, join), out, f"bud, {lname}, joins {jname}"); n += 1
    consts["TILE_BLOCK"] = n;    tile(BLOCK, out, "solid block"); n += 1
    out += ["TilesEnd::", ""]
    open(os.path.join(src, "gfx.asm"), "w").write("\n".join(out))

    cm = ["; GENERATED by art/make_gfx.py. Text characters -> font tile numbers, plus tile numbers.",
          'CHARMAP " ", 0']
    cm += [f'CHARMAP "{ch}", {order.index(ch) + 1}' for ch in order]
    cm += [f"DEF {k} EQU {v}" for k, v in consts.items()]
    cm.append(f"DEF TILE_DIGIT0 EQU {order.index('0') + 1}")
    cm.append(f"DEF TILE_ARROW_R EQU {order.index('>') + 1}")
    cm.append(f"DEF TILE_ARROW_L EQU {order.index('<') + 1}")
    open(os.path.join(src, "charmap.inc"), "w").write("\n".join(cm) + "\n")
    print("tiles:", n, consts)


if __name__ == "__main__":
    main()
