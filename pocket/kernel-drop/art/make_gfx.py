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
CLOUD = [   # 24x16: six tiles (top row left to right, then bottom row)
"........................",
"..........#####.........",
"........##-----##.......",
"...###.#---------#......",
"..#---#-----------####..",
".#-----------------.--#.",
"#----------------------#",
"#----------------------#",
"#-----------------------#"[:24],
"#+--------------------+#",
".#++----------------++#.",
"..#+++++--------+++++#..",
"...##++++++++++++++##...",
".....##############.....",
"........................",
"........................",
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
SOIL_TOP = [  # grass on top of the soil (two versions, every other column)
"#..#.#..",
"+#.++#.#",
"++#++++#",
"-+++-+++",
"########",
"#+######",
"####-###",
"##+#####",
]
SOIL_TOP2 = [
".#..#..#",
"#+.#+.#+",
"++#++#++",
"+-++++-+",
"########",
"#####+##",
"#-######",
"######+#",
]
SOIL = [
"########",
"###+####",
"#-######",
"#####+##",
"#+######",
"####-###",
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
# Big sky clouds (background, 4x2 tiles). Filled with colour 0 (the sky's own
# colour) and outlined, so the plant can grow across them without a box showing.
SKY_CLOUD = [
"................................",
"...........####.................",
".........##....##...###.........",
"....###.#........###...#........",
"...#...#................##......",
"..#.......................#.....",
".#.........................##...",
"#............................#..",
"#.............................#.",
".#-..........................-#.",
"..##--....................---#..",
"....###-------....-------###....",
".......###############.###......",
"................................",
"................................",
"................................",
]

def fill_inside(art, inside="-", shade="+"):
    # Colour the inside of an outlined shape: every '.' that can't be reached
    # from the border is inside. The '-' shading along the bottom becomes '+'.
    h, w = len(art), len(art[0])
    g = [list(r.replace("-", shade)) for r in art]
    out = set()
    todo = [(x, y) for x in range(w) for y in (0, h - 1)] + [(x, y) for y in range(h) for x in (0, w - 1)]
    while todo:
        x, y = todo.pop()
        if (x, y) in out or not (0 <= x < w and 0 <= y < h) or g[y][x] != ".":
            continue
        out.add((x, y))
        todo += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
    for y in range(h):
        for x in range(w):
            if g[y][x] == "." and (x, y) not in out:
                g[y][x] = inside
    return ["".join(r) for r in g]

# Light grey inside with a dark underside: in the daytime shades it's a pale
# cloud on white, in the haze shades (light 0 and 1 swap) a white cloud on grey.
SKY_CLOUD = fill_inside(SKY_CLOUD)
# Stars for the evening sky up high (colour 1: white in the evening shades).
STAR1 = ["........", "...-....", "..---...", "...-....", "........", "........", "........", "........"]
STAR2 = ["........", "........", "........", "........", "......-.", "........", "........", "........"]
# Fades: dither the darker sky above a band edge down into the band below.
# ('+' shows dark grey in the haze shades, '-' light grey in the day shades.)
def fade(c):
    return [c+"."+c+"."+c+"."+c+".", "."+c+"."+c+"."+c+"."+c, c+"..."+c+"...", ".."+c+"..."+c+".",
            c+"......."[:7], "....."+c+"..", "........", "........"]
FADE_DUSK = fade("+")
FADE_HAZE = fade("-")
GOAL = ["........", "........", "........", "........", "++..++..", "........", "........", "........"]

def horizon():
    """The scenery just above the soil: 20 x 8 tiles (160 x 64 pixels).
    A silo and a barn on the left, a tree on the right, low hills behind and a
    fence. The middle (columns 7-11) stays open sky, because that's where the
    plant grows (its tiles have a plain sky-coloured background)."""
    import math
    W, H = 160, 64
    g = [["."] * W for _ in range(H)]
    def put(x, y, ch):
        if 0 <= x < W and 0 <= y < H:
            g[y][x] = ch
    # Far hills (light, dithered top edge).
    for x in range(W):
        top = int(44 + 5 * math.sin(x / 13.0) + 3 * math.sin(x / 5.0 + 1))
        for y in range(top, H):
            put(x, y, "-" if (y > top + 1 or (x + y) % 2 == 0) else ".")
    # Near hills (darker, with a dark outline and a few light specks).
    for x in range(W):
        top = int(54 + 3 * math.sin(x / 9.0 + 2) + 2 * math.sin(x / 4.0))
        put(x, top, "#")
        for y in range(top + 1, H):
            put(x, y, "-" if (x * 7 + y * 3) % 11 == 0 else "+")
    # Silo: columns 1-2 (x 8-23), a rounded top.
    for y in range(6, H):
        for x in range(9, 23):
            if y < 10:
                # dome
                dx = x - 15.5
                if dx * dx + (y - 10) * (y - 10) * 4 > 49:
                    continue
            edge = x in (9, 22) or (y < 10 and abs(x - 15.5) + (10 - y) * 1.5 > 6)
            ch = "#" if edge else ("+" if x >= 19 else "-")
            if not edge and y % 8 == 0:
                ch = "+"
            put(x, y, ch)
    for x in range(10, 22):
        put(x, 9, "#")
    # Barn: columns 3-6 (x 24-55), rows 4-7 of the picture (y 32-63).
    for y in range(32, H):
        for x in range(25, 55):
            # gambrel roof
            mid = 40
            d = abs(x - mid)
            roof_top = 32 + (d - 6) if d > 6 else 32
            roof_top = 32 + max(0, d - 6) * 1
            if y < roof_top:
                continue
            if y < 42:
                ch = "#" if (y == roof_top or x in (25, 54)) else ("+" if (x + y) % 2 else "#")
            else:
                ch = "#" if x in (25, 54) or y == 42 else ("+" if x % 4 else "#")
            put(x, y, ch)
    # barn door with a cross
    for y in range(50, H):
        for x in range(34, 47):
            ch = "-"
            if x in (34, 46) or y == 50:
                ch = "#"
            elif abs((x - 34) - (y - 50) * 12 / 13) < 1 or abs((46 - x) - (y - 50) * 12 / 13) < 1:
                ch = "#"
            put(x, y, ch)
    # Tree: columns 14-16 (x 112-135).
    for y in range(40, H):
        for x in range(122, 126):
            put(x, y, "#" if x in (122, 125) else "+")
    for y in range(14, 46):
        for x in range(110, 138):
            dx, dy = x - 124, y - 30
            r2 = dx * dx + dy * dy
            if r2 > 170:
                continue
            if r2 > 140:
                ch = "#"
            elif dx < -2 and dy < -2 and (x + y) % 2 == 0:
                ch = "-"
            else:
                ch = "+" if (x * 3 + y * 5) % 7 else "#"
            put(x, y, ch)
    # Fence along the bottom (not in the open middle).
    for x in range(W):
        if 56 <= x < 96:
            continue
        if x % 16 in (2, 3):
            for y in range(52, H):
                put(x, y, "#")
        put(x, 55, "#")
        put(x, 60, "#")
    # Keep the middle open sky.
    for y in range(H):
        for x in range(56, 96):
            g[y][x] = "."
    return ["".join(r) for r in g]


# --- The plant (background tiles) ------------------------------------------------
# Each stem tile joins the middle of the tile to some of its 4 edges. The joins
# are 4 bits: 1 = up, 2 = down, 4 = left, 8 = right (same as PLANT_xxx in main.asm).
# 16 plain stems, then the same 16 with a leaf on a free side.
# Leaves are drawn over the stem's outline, so they look joined on.
LEAF_L = ["##......", "#+#.....", "#++#....", "#+++....", ".#++....", "..##....", "........", "........"]
LEAF_R = ["........", "........", "......##", ".....#+#", "....#++#", "....+++#", "....++#.", "....##.."]

def overlay(base, art):
    rows = [list(r) for r in base]
    for y, line in enumerate(art):
        for x, ch in enumerate(line):
            if ch != '.':
                rows[y][x] = ch
    return ["".join(r) for r in rows]

def stem(mask, leaf=False):
    # The stem is 4 pixels thick (columns / rows 2-5): a black outline on both
    # sides, with a light and a dark stripe inside so it looks round.
    g = [["."] * 8 for _ in range(8)]
    on = set((x, y) for x in range(2, 6) for y in range(2, 6))     # the middle knot
    if mask & 1: on |= set((x, y) for x in range(2, 6) for y in range(0, 2))
    if mask & 2: on |= set((x, y) for x in range(2, 6) for y in range(6, 8))
    if mask & 4: on |= set((x, y) for x in range(0, 2) for y in range(2, 6))
    if mask & 8: on |= set((x, y) for x in range(6, 8) for y in range(2, 6))
    for (x, y) in on:
        # Outline where the stem meets the sky inside this tile (at the tile's
        # edge the stem carries on into the next tile, so no outline there).
        edge = any(0 <= x + dx < 8 and 0 <= y + dy < 8 and (x + dx, y + dy) not in on
                   for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        if edge:
            g[y][x] = "#"
        else:
            # Dark grey inside (not light grey: the higher sky shades turn
            # light grey into white, and the stem should stay solid up there).
            g[y][x] = "+"
    rows = ["".join(r) for r in g]
    if leaf:
        if not mask & 4:
            rows = overlay(rows, LEAF_L)
        if not mask & 8:
            rows = overlay(rows, LEAF_R)
    return rows

# Buds: the growing tips. 3 looks (fine, thirsty, wilted) x 3 joins (down, left, right).
BUD_FINE = ["..####..", ".#----#.", "#--++--#", "#-+--+-#", "#--++--#", ".#----#.", "..####.."]
BUD_THIRSTY = ["........", "........", "..####..", ".#++++#.", "#+++++#.", "#++++#..", ".####..."]
BUD_WILTED = ["........", "........", "........", "........", "###.....", "#++###..", ".##++++#", "..#####."]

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
    consts["TILE_CLOUD"] = n
    for ty in (0, 8):
        for tx in (0, 8, 16):
            tile([l[tx:tx + 8] for l in CLOUD[ty:ty + 8]], out, "rain cloud part"); n += 1
    consts["TILE_DROP"] = n;     tile(DROP, out, "water drop");  n += 1
    consts["TILE_SOIL_TOP"] = n; tile(SOIL_TOP, out, "grass on soil"); n += 1
    tile(SOIL_TOP2, out, "grass on soil, second version"); n += 1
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
    consts["TILE_SKYCLOUD"] = n
    for ty in (0, 8):
        for tx in range(0, 32, 8):
            tile([l[tx:tx + 8] for l in SKY_CLOUD[ty:ty + 8]], out, "sky cloud part"); n += 1
    consts["TILE_STAR"] = n;     tile(STAR1, out, "star"); n += 1
    tile(STAR2, out, "small star"); n += 1
    consts["TILE_GOAL"] = n;     tile(GOAL, out, "goal line"); n += 1
    consts["TILE_FADE"] = n;     tile(FADE_DUSK, out, "evening fading into haze"); n += 1
    tile(FADE_HAZE, out, "haze fading into day"); n += 1
    # The scenery above the soil: cut into tiles, the same tiles shared.
    pic = horizon()
    hmap, seen = [], {"........" * 8: 0}
    consts["TILE_HORIZON"] = n
    for ty in range(0, 64, 8):
        for tx in range(0, 160, 8):
            t = [l[tx:tx + 8] for l in pic[ty:ty + 8]]
            key = "".join(t)
            if key not in seen:
                seen[key] = n
                tile(t, out, "scenery"); n += 1
            hmap.append(seen[key])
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
    # The scenery's map: which tile goes in each of its 20 x 8 spots (0 = sky).
    out += ["; The scenery above the soil: 8 rows of 20 tiles.", "HorizonMap::"]
    for r in range(8):
        out.append("    db " + ", ".join(str(v) for v in hmap[r * 20:(r + 1) * 20]))
    out.append("")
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
