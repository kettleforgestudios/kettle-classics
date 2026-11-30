"""Turns the title picture (title_art.py) into GBC tiles, a tile map and colours.

The GBC shows the background as 8x8 tiles. Each tile can use only 4 colours,
picked from one of 8 background palettes. So this script:
  1. finds 8 palettes of 4 colours that fit the picture best (trying many
     starting guesses and keeping the one with the smallest colour error),
  2. redraws every tile with its best palette,
  3. keeps one copy of each tile that repeats (the wallpaper, the floor...),
  4. writes src/title.inc: the tiles, the map, each spot's palette, the
     palettes, and the two versions of the PRESS START rows (on / off).
Usage: python3 art/make_title.py [preview.png]   (a preview needs Pillow)
"""
import itertools
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))
import title_art

TW, TH = 20, 18                # the screen is 20 x 18 tiles
BLINK_ROWS = (14, 15)          # tile rows that hold PRESS START


def tiles_of(px):
    out = []
    for ty in range(TH):
        for tx in range(TW):
            out.append([px[ty * 8 + y][tx * 8 + x] for y in range(8) for x in range(8)])
    return out


def dist(a, b):
    return (a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2 + (a[2] - b[2]) ** 2


def hist(pixels):
    h = {}
    for c in pixels:
        h[c] = h.get(c, 0) + 1
    return h


def cost(h, pal):
    return sum(n * min(dist(c, p) for p in pal) for c, n in h.items())


def best_four(h):
    """The 4 colours (from those used) that keep this colour mix closest."""
    colours = list(h)
    if len(colours) <= 4:
        return tuple(colours)
    return min(itertools.combinations(colours, 4), key=lambda pal: cost(h, pal))


def exact_palettes(hists):
    """If every tile's colours can be packed into 8 palettes with no colour
    changed at all, do that (first-fit, biggest colour sets first)."""
    sets = {frozenset(h) for h in hists}
    pals = []
    for s in sorted(sets, key=len, reverse=True):
        for i, p in enumerate(pals):
            if len(p | s) <= 4:
                pals[i] = p | s
                break
        else:
            pals.append(set(s))
    return [tuple(sorted(p)) for p in pals] if len(pals) <= 8 else None


def fit_palettes(hists, rounds=40, tries=12):
    exact = exact_palettes(hists)
    if exact:
        return exact + [exact[0]] * (8 - len(exact))
    rng = random.Random(1)
    best = None
    for t in range(tries):
        # Start: 8 palettes from random tiles' own best colours.
        pals = [best_four(h) for h in rng.sample(hists, 8)]
        for _ in range(rounds):
            groups = [dict() for _ in pals]
            for h in hists:
                i = min(range(len(pals)), key=lambda k: cost(h, pals[k]))
                for c, n in h.items():
                    groups[i][c] = groups[i].get(c, 0) + n
            new = [best_four(g) if g else pals[i] for i, g in enumerate(groups)]
            if new == pals:
                break
            pals = new
        total = sum(min(cost(h, p) for p in pals) for h in hists)
        if best is None or total < best[0]:
            best = (total, pals)
    return best[1]


def main():
    on = tiles_of(title_art.draw(True))
    off = tiles_of(title_art.draw(False))
    blink_spots = [ty * TW + tx for ty in BLINK_ROWS for tx in range(TW)]
    every = on + [off[i] for i in blink_spots]
    hists = [hist(t) for t in every]
    pals = [tuple(p) + (p[-1],) * (4 - len(p)) for p in fit_palettes(hists)]

    tiles, index = [], {}

    def place(pixels):
        h = hist(pixels)
        pi = min(range(8), key=lambda k: cost(h, pals[k]))
        pal = pals[pi]
        nums = tuple(min(range(4), key=lambda k: dist(c, pal[k])) for c in pixels)
        if nums not in index:
            index[nums] = len(tiles)
            tiles.append(nums)
        return index[nums], pi, [pal[n] for n in nums]

    tmap, attr, shown = [], [], []
    for t in on:
        n, p, colours = place(t)
        tmap.append(n); attr.append(p); shown.append(colours)
    blink_off = [place(off[i])[:2] for i in blink_spots]
    assert len(tiles) <= 256, f"{len(tiles)} tiles: too many for one tile bank"

    here = os.path.dirname(__file__)
    with open(os.path.join(here, '..', 'src', 'title.inc'), 'w') as f:
        f.write("; Made by art/make_title.py from art/title_art.py. Don't edit by hand.\n")
        f.write(f"DEF TITLE_TILE_COUNT EQU {len(tiles)}\n")
        f.write(f"DEF TITLE_BLINK_ROW EQU {BLINK_ROWS[0]}\n\n")
        f.write("TitleTiles:\n")
        for t in tiles:
            row_bytes = []
            for y in range(8):
                lo = hi = 0
                for x in range(8):
                    v = t[y * 8 + x]
                    lo |= (v & 1) << (7 - x)
                    hi |= (v >> 1) << (7 - x)
                row_bytes += [lo, hi]
            f.write("    db " + ", ".join(f"${b:02X}" for b in row_bytes) + "\n")
        f.write("TitleTilesEnd:\n\n")
        f.write("; Which tile goes in each spot, 20 per row.\nTitleMap:\n")
        for ty in range(TH):
            f.write("    db " + ", ".join(f"${v:02X}" for v in tmap[ty * TW:(ty + 1) * TW]) + "\n")
        f.write("\n; Each spot's palette. Bit 3 = the tile is in video bank 1.\nTitleAttr:\n")
        for ty in range(TH):
            f.write("    db " + ", ".join(f"${v | 8:02X}" for v in attr[ty * TW:(ty + 1) * TW]) + "\n")
        f.write("\n; The PRESS START rows with the words hidden: tiles, then attributes.\nTitleOffMap:\n")
        for r in range(len(BLINK_ROWS)):
            f.write("    db " + ", ".join(f"${n:02X}" for n, p in blink_off[r * TW:(r + 1) * TW]) + "\n")
        f.write("TitleOffAttr:\n")
        for r in range(len(BLINK_ROWS)):
            f.write("    db " + ", ".join(f"${p | 8:02X}" for n, p in blink_off[r * TW:(r + 1) * TW]) + "\n")
        f.write("\nTitlePalettes:\n")
        for p in pals:
            f.write("    " + "\n    ".join(f"rgb {c[0]}, {c[1]}, {c[2]}" for c in p) + "\n")
    print(f"title: {len(tiles)} tiles, palettes:", pals)

    if len(sys.argv) > 1:
        from PIL import Image
        im = Image.new('RGB', (160, 144))
        for i, colours in enumerate(shown):
            tx, ty = i % TW, i // TW
            for k, c in enumerate(colours):
                im.putpixel((tx * 8 + k % 8, ty * 8 + k // 8), tuple(v * 8 + v // 4 for v in c))
        im.resize((640, 576), Image.NEAREST).save(sys.argv[1])


main()
