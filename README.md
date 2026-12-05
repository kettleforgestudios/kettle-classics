# Kettle Classics

Original games by **Kettle Forge Studios**, one for each system Kernelcade supports.
They follow Kip, a popcorn kernel, from seed to POP. The games tell one loose, connected story in the order below. Each chapter has its own genre and should work on its own. Kip's growth, recurring characters or places, and the consequences of earlier chapters carry the story across systems. The series moves toward more complex consoles, giving later chapters room for broader mechanics and presentation.

| System (Kernelcade label) | Game | Genre | Status |
|---|---|---|---|
| Pocket | *Kernel Drop*: water a plant so it grows sky-high; follow it as it wanders, splash the bugs | arcade / timing | **reworked** on dev (Dec 5 2026): growing plant, Story, Endless, Lab |
| Pocket Color | [*Kip's Parlor*](gbc/kips-parlor/DESIGN.md) (working title) | classic two-player games: Checkers, Reversi, Dots and boxes, Four in a row; vs Kip, 2 players, link | all four games playable on dev; main has Checkers |
| 8-Bit | [*Fields of Silk*](8-bit/fields-of-silk/DESIGN.md) | field restoration / territory capture | NES Alpha 2 |
| 16-Bit GEN | *Hull Breach* | shoot-'em-up | planned |
| 16-Bit | *Kettle Pop* (finale) | Mode 7 flyer / 2.5D showcase | planned |
| Pocket 32 | [*Seedbound*](pocket-32/seedbound/DESIGN.md) (was Planting Puzzle, moved from Pocket Color) | side-scrolling platformer, heat up and POP over cliffs; 2.5D showcase | Alpha 4 |

Every game is original (code, art, music), uses every button on its system, and has a
hidden Lab mode for testing. The built games are bundled in Kernelcade as built-in games.

## Branches: dev and main

Same setup as Kernelcade's Dev and Main (owner's choice, Nov 29 2026).

- **dev:** all new work lands here. Every push builds and tests every game and publishes
  the `kernel-drop-dev`, `kips-parlor-dev` and `fields-of-silk-dev` releases.
- **main:** only what the owner approves gets merged from dev. A push to main publishes the
  `<game>-latest` releases, which Kernelcade Main uses.

### Push rule (owner's rule, Nov 30 2026)

Work is committed locally on dev and only pushed when the owner says "push". A push goes to
all three places at once:

1. **GitHub dev:** CI builds and tests every game and publishes the `<game>-dev` releases.
2. **The website's games** (kettleforgestudios.com): its sync workflows take the `-dev` builds.
3. **Kernelcade Dev:** its dev build takes the `-dev` builds (Kernelcade Main keeps `-latest`).

When CI passes, its `downstream` job starts the website syncs and a Kernelcade dev build right
away. That needs the repository secret `DOWNSTREAM_TOKEN`: a fine-grained token with
"Actions: read and write" on `kettleforgestudios.github.io` and `kernelcade`. Until it exists,
whoever pushed starts those workflows by hand after CI passes: on the website, *Sync Kernel
Drop*, *Sync Kip's Parlor* and *Sync Fields of Silk*; on Kernelcade, *build-apk* on `dev`.

`main` stays approved-only: nothing here merges or pushes to `main`.

## Layout

```
pocket/kernel-drop/   Kernel Drop (Game Boy, RGBDS assembly; art/make_gfx.py turns ASCII art into tiles)
gbc/kips-parlor/      Kip's Parlor (GBC, RGBDS assembly; link play via shared/link/)
8-bit/fields-of-silk/ Fields of Silk (NES, cc65 + Python-generated tile data)
pocket-32/seedbound/  Seedbound (Pocket 32, C built with clang/LLVM, no kit or library)
pocket-color/seed-room/ the old Pocket Color puzzle that became Seedbound, kept for reference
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
