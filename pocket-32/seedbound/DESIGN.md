# Seedbound (Pocket 32)

Original Kettle Forge Studios game for **Pocket 32**. It started on Pocket Color as *Seed Room*
(`pocket-color/seed-room/`). On Dec 4 2026 the owner moved it here so every system has exactly
one game, and on Dec 5 2026 asked for it to become a fun platformer that looks great in
Kernelcade's 2.5D view. It is also the game in the Kernelcade 2.5D demo clip. On Dec 5 2026 the owner named it
*Seedbound* (for now); it was *Planting Puzzle* before that.

## Status: Alpha 4

One side-scrolling level, 2048 pixels long (`level.py`, with a letter picture in `level.txt`).
Kip runs and jumps from the start to the flower at the far end, picking up seeds and
squashing beetles. Two cliffs are too high to jump, so Kip heats up and POPs over them.
Falling in water sends Kip back to the last hot stone (or the start). Bumping a beetle knocks
Kip back, cools him off and costs a seed.

## The pop (owner's idea, Dec 5 2026; replaced vine planting)

- Hold **B** on the ground and Kip stands still and heats up: he shakes harder and harder,
  turns from yellow to orange to red (then flickers white-hot), puffs steam, and a heat meter
  fills over his head. It takes about a second (64 frames). Let go early and he cools off.
- When the meter is full he overheats and **POPs** with a bang, shooting straight up about 13
  tiles (three times a normal jump), enough for the tallest cliff.
- In the air he's a fluffy piece of popcorn: he falls slowly and can be steered gently left and
  right. Landing turns him back into a kernel. Popping is free, but he must land first.
- He can pop anywhere on the ground (owner's choice). The glowing **hot stones** in front of the
  tall cliffs heat him twice as fast and save your place for a restart.
- A few seeds float up high where only a pop reaches them.
- Ideas for later (owner, Dec 5 2026): popcorn-flavour power-ups. Caramel: stick to and climb
  walls, swing from caramel drips. Kettle corn: a second pop in midair. Butter: slide through
  low gaps.

## Controls (every button does something)

| Button | What it does |
|---|---|
| D-pad left / right | run |
| A | jump (hold for a higher jump; hold when landing on a beetle to bounce higher) |
| Down + A | drop through a log or leaf |
| B | hold to heat up; when the meter fills, Kip POPs high into the air |
| R | hold to sprint |
| L | hold to look further ahead |
| Start | start, pause |
| Select | hints over Kip's head on / off |

Jumps are forgiving: you can still jump a few frames after running off an edge, and pressing A
just before landing still jumps.

## Layers (made for Kernelcade's 2.5D view)

| Layer | What's on it | Scroll speed | Priority |
|---|---|---|---|
| BG3 | sky gradient and clouds (clouds drift) | 1/4 | 3 (back) |
| BG2 | two ridges of distant hills with pines | 1/2 | 2 |
| BG1 | the ground, logs, soil, vines, water | 1 | 1 |
| sprites | Kip, his shadow, beetles, seeds, the flower | with the ground | 1 |
| BG0 | dark foreground grass and hanging leaves | 1.5 | 0 (front) |
| sprites | seed counter, title and messages | fixed | 0 |

Each layer has its own palette with strong contrast (light sky, blue-purple hills, bright
ground, near-black foreground), so the depths read clearly.

## Pocket 32 showcase

- Four layers scrolling at four speeds (parallax), with the ground map streamed in column by
  column because the level is wider than the hardware map.
- Water ripples by rotating palette colours; Kip's shadow is see-through (colour blending).

## Build

Needs clang and ld.lld (LLVM, Apache-2.0 with LLVM exception) and Python 3. No other kit or
library: `crt0.s` starts the system, `gba.ld` says where things go in memory, `main.c` is the
game, `art.py` paints the art and packs it with the level into `art.h`, and `header.py` fills in
the cartridge header (the logo area stays empty).

```
make -C pocket-32/seedbound        # -> seedbound.gba
```

## Tested

A test bot played the whole level in an emulator, both walking and sprinting (planting both
vines, crossing every pond, reaching the flower). Alpha 4: a test bot (save-state search) played
it through Kernelcade's Pocket 32 core, popping over both tall cliffs and reaching the flower. The same run was played through Kernelcade's
own Pocket 32 core and 2.5D renderer to make the demo clip.

## Not done yet

- Lab mode (button test, counters) behind a build switch, as RULES.md asks.
- More levels, and story links to the other chapters.
- Music and Kip's motif on the Pocket 32 sound channels.

Playable in the browser at kettleforgestudios.com/play-p32 (Kernelcade's Pocket 32 core built for the web).
