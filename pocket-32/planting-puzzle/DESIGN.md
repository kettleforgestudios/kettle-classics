# Planting Puzzle (Pocket 32)

Original Kettle Forge Studios game for **Pocket 32**. It started on Pocket Color as *Seed Room*
(`pocket-color/seed-room/`). On Dec 4 2026 the owner moved it here so every system has exactly
one game (Kip's Parlor is the Pocket Color game).

## Status: Alpha 1

One room, the same puzzle as the Pocket Color version, redrawn for the bigger screen:
pick up the seed, pull the leaf bridge across the ditch, cross, and plant the seed in the soil
on the far bank. A flower blooms when it's done.

## Controls (every button does something)

| Button | What it does |
|---|---|
| D-pad | walk one square at a time |
| A | pick up the seed / plant it on the soil |
| B | on either peg beside the ditch: pull the leaf bridge across (or back) |
| L | hold to look: a sparkle hops over the next thing to do |
| R | hold to hurry (walk twice as fast) |
| Select | hints on / off |
| Start | reset the room |

## Pocket 32 showcase

- The ditch water ripples: three palette colours rotate every 12 frames, so no tiles are redrawn.
- Kip's shadow is a see-through sprite mixed with the ground by the colour blending unit.

## Layers (for Kernelcade's 2.5D view)

- BG0: the text bands at the top and bottom (HUD, front).
- BG1: the room (the ground you walk on).
- Sprites: Kip, his shadow, the seed and the sparkle (actors).

## Build

Needs clang and ld.lld (LLVM, Apache-2.0 with LLVM exception) and Python 3. No other kit or
library: `crt0.s` starts the system, `gba.ld` says where things go in memory, `main.c` is the
game, `art.py` turns the ASCII art into `art.h`, and `header.py` fills in the cartridge header
(the logo area stays empty).

```
make -C pocket-32/planting-puzzle        # -> planting-puzzle.gba
```

## Not done yet

- Lab mode (button test, counters) behind a build switch, as RULES.md asks.
- More rooms, and a link to the story chapters around it.
- Kip's motif played on the Pocket 32 sound channels.
- A browser player for Pocket 32 games on the website.
