# Kettle Classics

Original games by **Kettle Forge Studios**, one for each system Kernelcade supports.
They follow Kip, a popcorn kernel, from seed to POP. The games tell one loose, connected story in the order below. Each chapter has its own genre and should work on its own. Kip's growth, recurring characters or places, and the consequences of earlier chapters carry the story across systems. The series moves toward more complex consoles, giving later chapters room for broader mechanics and presentation.

| System (Kernelcade label) | Game | Genre | Status |
|---|---|---|---|
| Pocket | *Kernel Drop*: water the seeds just right | arcade / timing | **done** (Story, Endless, Lab; gentler First Rain stage) |
| Pocket Color | [*Seed Room*](pocket-color/seed-room/DESIGN.md) (working title) | one-screen planting puzzle | Alpha 1 |
| GBC | [*Kip's Parlor*](gbc/kips-parlor/DESIGN.md) (working title, will replace Seed Room) | classic two-player games: Checkers, Reversi, Dots and boxes, Four in a row; vs Kip, 2 players, link | all four games playable on dev; main has Checkers |
| 8-Bit | [*Fields of Silk*](8-bit/fields-of-silk/DESIGN.md) | field restoration / territory capture | NES Alpha 2 |
| 16-Bit GEN | *Hull Breach* | shoot-'em-up | planned |
| 16-Bit | *Kettle Pop* (finale) | Mode 7 flyer / 2.5D showcase | planned |
| Pocket 32 (bonus) | caramel-corn sequel | TBD | idea |

Every game is original (code, art, music), uses every button on its system, and has a
hidden Lab mode for testing. The built games are bundled in Kernelcade as built-in games.

## Branches: dev and main

Same setup as Kernelcade's Dev and Main (owner's choice, Nov 29 2026).

- **dev:** all new work lands here. Every push builds test ROMs of every game and saves
  them as downloadable artifacts on the GitHub Actions run.
- **main:** only what the owner approves gets merged from dev. A push to main also publishes
  the `kernel-drop-latest` and `kips-parlor-latest` releases, which the website and
  Kernelcade pick up automatically.

## Layout

```
pocket/kernel-drop/   Kernel Drop (Game Boy, RGBDS assembly; art/make_gfx.py turns ASCII art into tiles)
gbc/kips-parlor/      Kip's Parlor (GBC, RGBDS assembly; link play via shared/link/)
8-bit/fields-of-silk/ Fields of Silk (NES, cc65 + Python-generated tile data)
shared/               Kip's style guide, art and sound shared across games
tools/gbtest/         headless test runner (uses SameBoy, MIT, test-only)
shared/sound/         Kip's motif (his "voice"), reused by every game
shared/link/          Kettle Link: two-player messages over the link port (LINK.md)
```

## Building Kernel Drop

Needs [RGBDS](https://rgbds.gbdev.io) v1.0.4 (MIT).

```
cd pocket/kernel-drop
make RGBDS=/path/to/rgbds/     # -> kernel-drop.gb
```

Test (needs a SameBoy source checkout, used only for testing):

```
SAMEBOY=/path/to/SameBoy RGBDS=/path/to/rgbds/ tools/gbtest/run.sh
```

The ROMs are hardware-accurate (they follow real Game Boy timing rules) but contain **no
Nintendo logo** in the header, so they don't boot on real hardware or with a Nintendo boot
ROM. They run in Kernelcade and in emulators that skip the boot ROM (the default in most).

## License

© 2026 Kettle Forge Studios. All rights reserved for now (license to be decided by the owner).
Build and test tools are not part of this repo: RGBDS (MIT) and SameBoy (MIT) are
downloaded at build/test time.
