"""Planting Puzzle: the level, built from simple pieces so it's easy to change.

The level is 256 tiles wide and 20 tiles tall (one tile is 8 x 8 pixels, so 2048 x 160 pixels).
Kip runs from the left to the flower on the right. Two cliffs are too high to jump: plant a
seed in the soil in front of them (B) and a vine grows with leaf platforms to climb.

Running `python3 art.py` also writes level.txt, a picture of the level in letters:
  #  ground     =  log (you can jump up through it and land on top)
  S  soil       ~  water (falling in sends Kip back to the last soil patch or the start)
  o  seed       b  beetle    F  the flower (goal)    K  Kip's start
"""

W, H = 256, 20

# Tile codes. main.c uses the same numbers (enum Tile).
AIR, DIRT, LOG, SOIL, WATER, STALK, LEAF, GOAL = range(8)

grid = [[AIR] * W for _ in range(H)]
seeds, beetles, soils = [], [], []
start = goal = None


def ground(x0, x1, top):
    """Solid ground from column x0 to x1 (both included), with its top surface at row `top`."""
    for x in range(x0, x1 + 1):
        for y in range(top, H):
            grid[y][x] = DIRT


def water(x0, x1):
    """A gap with water at the bottom."""
    for x in range(x0, x1 + 1):
        for y in (18, 19):
            grid[y][x] = WATER


def log(x0, x1, row):
    for x in range(x0, x1 + 1):
        grid[row][x] = LOG


def seed(x, row):
    """A seed floating in the air at tile (x, row)."""
    seeds.append((x * 8, row * 8))


def seed_line(x0, x1, row, step=2):
    for x in range(x0, x1 + 1, step):
        seed(x, row)


def beetle(x, top):
    """A beetle that walks back and forth on the ground whose top is at row `top`."""
    beetles.append((x * 8, top * 8 - 14))


def soil(x, top, height):
    """A soil patch. Planting a seed grows a vine `height` tiles tall, with a leaf
    platform 4 tiles up (and another 7 tiles up if the vine is tall enough)."""
    grid[top][x] = SOIL
    soils.append((x, top, height))


# ---- The level, left to right ----------------------------------------------------
ground(0, 23, 16)
start = (3 * 8, 16 * 8 - 14)
seed_line(9, 17, 14)

ground(24, 39, 14)                      # a step up
beetle(34, 14)

water(40, 44)                           # first gap, with a log and bonus seeds above it
log(41, 43, 11)
seed_line(41, 43, 8, 1)

ground(45, 63, 16)
seed_line(47, 55, 13)
beetle(52, 16)
soil(61, 16, 4)                         # first vine: the cliff ahead is too high to jump
ground(64, 82, 8)
seed_line(66, 80, 5, 3)
beetle(73, 8)

ground(83, 90, 11)                      # walk down the far side
ground(91, 104, 16)
log(97, 101, 12)
seed_line(97, 101, 9)
beetle(94, 16)
beetle(103, 16)

water(105, 118)                         # the long pond: hop across the logs
log(108, 110, 13)
log(113, 115, 11)
seed(109, 10)
seed(114, 8)

ground(119, 137, 16)
seed_line(121, 129, 13)
beetle(127, 16)
soil(135, 16, 7)                        # tall vine: two leaf platforms
ground(138, 160, 5)
seed_line(140, 158, 2, 3)
beetle(150, 5)

ground(161, 170, 12)
ground(171, 182, 16)
beetle(176, 16)

water(183, 196)                         # log staircase
log(185, 187, 14)
log(189, 191, 12)
log(193, 195, 10)
seed(186, 11)
seed(190, 9)
seed(194, 7)

ground(197, 215, 12)
seed_line(199, 213, 9, 3)
beetle(203, 12)
beetle(211, 12)

ground(216, 255, 16)
soil(219, 16, 4)                        # a bonus vine up to a log full of seeds
log(222, 227, 8)
seed_line(222, 227, 5, 1)
goal = (246 * 8, 16 * 8 - 32)
for y in range(12, 16):
    for x in (246, 247):
        grid[y][x] = GOAL
for y in range(H):                      # a wall at the very end
    grid[y][W - 1] = DIRT


def picture():
    chars = {AIR: '.', DIRT: '#', LOG: '=', SOIL: 'S', WATER: '~', GOAL: 'F'}
    rows = [[chars[c] for c in r] for r in grid]
    for (x, y) in seeds:
        rows[y // 8][x // 8] = 'o'
    for (x, y) in beetles:
        rows[(y + 14) // 8 - 1][x // 8] = 'b'
    rows[(start[1] + 14) // 8 - 1][start[0] // 8] = 'K'
    return '\n'.join(''.join(r) for r in rows) + '\n'
