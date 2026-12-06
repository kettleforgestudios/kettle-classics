# Kernel Drop: design doc (draft)

Original Kettle Forge Studios game for the **Pocket** (Game Boy) system. It stays a Pocket
(original Game Boy, DMG) game on purpose (owner's rule, Nov 30 2026): no Pocket Color version,
no GBC-only features. Chapter 1 of the
kernel's journey (seed → field → harvest → silo → kettle → POP). Working titles and names
are placeholders.

Status (Dec 6 2026): graphics upgrade landed (see Presentation). Dec 5 2026: **reworked into the growing-plant game** (owner's idea, Dec 5 2026), on
`dev`, waiting for the owner's "push". The old seed-row game (Nov 22 2026, bundled into Kernelcade
from f1458ab) is replaced. Still a Pocket (DMG) game: no Pocket Color features.

What's in:
- **The plant:** a seed sprouts in the soil. You steer the rain cloud and water the growing tip
  (the bud). Every drop that hits the bud adds water; with enough, the plant grows one piece:
  straight up while it's young (under 4 tall), then usually up, and now and then it **wanders**
  left or right for 1-4 pieces (a little tune plays), so you have to follow it with the cloud.
  It never splits: there is only ever one bud (owner, Dec 5 2026: the only reasons to stop watering
  the bud should be to fight off a bug or to follow the bud when it moves). How often and how far it
  wanders is set per stage. A bud with no water left droops; left dry for 4 more seconds it
  **wilts** and the stage is lost.
- **Scrolling:** the world is 20 x 64 tiles (512 pixels tall). The screen scrolls up to follow the
  top of the plant (and down a bit if a low bud would drop out of view). The 32-row background map
  is used as a ring: a world row is drawn just before it scrolls in (two rows per VBlank at most).
  A dotted goal line crosses the sky at the goal height; faint puffs of cloud show the sky moving.
- **Bugs** (bugs stages): a little beetle picks a piece of stem on screen, flies in from the side
  and chews for 3 seconds. Splash it to knock it off (10 points). If it bites through, that piece and
  everything that grew from it falls off (a few pieces tumble down as sprites): the height and
  10 points per piece are lost. The stump becomes the new bud.
- **Clear / lose:** grow to the goal height to clear the stage. If the bud wilts first, Story
  retries the stage and Endless is over.
- **Story mode:** 6 stages. 1 First Sprout (goal 16, rare short wanders), 2 Sunny Day (sun, 22),
  3 Windy (wind, 26), 4 Bugs (30), 5 Two Bugs (two bugs + sun, 36, longer wanders), 6 Kip Corn
  (sun + wind + bugs, 44, wanders most). Each stage shows its name and a hint for 2 s (Start skips). Clearing stage 6
  turns the top of the stalk into Kip's corn, Kip pops out on top, and the ending shows the
  Chapter 2 code and the score.
- **Endless mode:** goal 16 on stage 1, +4 each stage (at most 56); twists unlock over stages 2-5
  (sun, wind, bugs, two bugs) and mix randomly; buds dry faster each stage. Game over keeps the high
  score, saved on the cartridge so it survives power-off.
- **Twists:** sun (out 5 s / away 5 s, buds dry twice as fast; sun shows top-right), wind (pushes
  drops 1 px every 4 frames, turns every 4 s; arrows top-left), bugs, two bugs at once.
- **Bottom panel** (window layer, never scrolls): the score bar "STAGE nn hh/gg sssss" (stage,
  height, goal, score), plus two message rows that slide up for the stage name, pause and result.
- **Score:** 10 points per piece grown, 10 per bug splashed, minus 10 per piece
  lost; 50 bonus for clearing a stage with no bites at all (with a screen shake and fanfare).
- **Music and sound:** title "Morning Field", play "Light Rain", ending "Sprouted" on the wave
  channel; Kip's motif when Kip's corn grows; the POP jingle on the ending; a buzz when a bug comes,
  a crunch when the stem breaks.
- **Lab mode:** hold Select + press Start on the title. Pages (Select + Start = next): button
  test, sound test (channels 1-4 + Kip's motif), sprites and layers (11 drops on one line:
  only 10 may show; window layer on/off; background scroll), timer (frames, seconds, DIV).
- **Hardware care:** screen jobs check there's enough VBlank left before writing video memory;
  the wave channel is switched off before writing wave memory or starting a note.
Placeholders for the owner to decide: game title, "Kip", the Chapter 2 code ("SILK-KIP-2").
Home: `kettleforgestudios/kettle-classics`, folder `pocket/kernel-drop/`. The built game
is copied into Kernelcade as a bundled original game (allowed by Kernelcade's ROM rule).

## Pitch

A seed sits in the soil. You steer a **rain cloud** and water the plant's growing tip so it
grows up, up, up. Now and then it wanders left or right, so you have to follow it, and bugs fly
in to chew the stem: splash them, or everything above the bite falls off. The last
stage grows Kip's own corn stalk, which leads into Chapter 2.

Genre: arcade / timing. Session: a polished 5-10 minute micro-game first.

## Core loop

1. Water the bud: each drop that hits it adds water.
2. Enough water: the plant grows one piece (and sometimes wanders sideways: follow it).
3. The bud slowly dries out; with no water it droops, then wilts.
4. Bugs come to chew the stem; splash them away.
5. Reach the goal height (the dotted line) to clear the stage. Bud wilted = stage lost.

## How the plant is stored (play.asm)

- `wGrid`: the tile in every spot of the 20 x 64 world (0 = sky; puffs and the goal line count as
  sky). Stem tiles are drawn from which of their 4 edges join other pieces (16 shapes, plus 16
  with leaves); buds have 3 looks (fine, thirsty, wilted) x 3 sides they grew from.
- `wCells`: the list of pieces in the order they grew (column, row, parent, joins), at most 250.
  A parent always comes before its children, so one pass from a bite finds every piece that falls;
  the list is then packed and every bud and bug gets its piece's new number.
- `wTips`: the bud (piece, water, dry time, wander direction and steps left, ...). There's room
  for 4, but the game only ever uses one now.

## Controls (uses every button, which doubles as a test)

| Button | Action |
|---|---|
| D-pad left / right | move the cloud |
| D-pad up / down | raise / lower the cloud (higher = wider spread, lower = precise) |
| A | single drop |
| B | hold to pour (unlimited water, short rest after a long pour) |
| Select | tip view: a little water gauge beside the bud |
| Start | pause |

## Modes

- **Story:** six short stages introducing each twist, ending with Kip's corn.
  The ending shows an unlock code for Chapter 2 (Kernelcade-only bonus).
- **Endless:** stages keep coming, score attack.
- **Lab mode (hidden, for testing):** button test (all 8 inputs), sound test (each of the
  4 sound channels), sprite/background/window test screens, timing/frame counter.

## Presentation

- 4-shade palette (original Game Boy look).
- Original pixel art only: Kip the kernel, cloud, drops, stems, leaves, buds, bugs, corn, sun.
- Original chiptune music and sound effects (drip, sprout, wilt, buzz, crunch).
- Screens: title, stage intro, play, pause, stage clear, game over, ending, Lab mode.
- Graphics upgrade (Dec 6 2026, owner asked for a better-looking game):
  - The sky changes as you climb: day near the ground, a light haze higher up, and a dark
    evening sky with stars near the top. This is the classic trick of switching the background
    shades (BGP) partway down the screen with the line-compare (STAT/LYC) interrupt. The switch
    happens in the quiet gap at the end of a line (HBlank), so the edge is clean. Dithered fade
    tiles soften each band edge.
  - Farm scenery along the ground: silo, barn, tree, hills and fence (the middle stays open
    for the plant). Big shaded clouds drift past as the screen scrolls.
  - Thicker 4-pixel stem with a black outline, bigger leaves and buds, two kinds of grass,
    a 24-pixel rain cloud, and a dark score bar with light text.

## Technical plan

- **Tools (decided Nov 22 2026): RGBDS assembly** (MIT; already used for Kernelcade's boot
  ROMs). Written with plain-English comments so the owner can learn from it.
- **Cartridge:** 32 KB ROM with an MBC1 chip and 8 KB of battery-backed RAM, used only for the
  high score (`src/save.asm`: "KDHS" + score + a check byte; a blank or scrambled chip just
  starts the high score at 0). The RAM is switched on only while it's read or written.
  Emulators and Kernelcade keep it in a .sav file. Header bytes $147/$149 are set in
  main.asm, so the build still uses only `rgbfix -f hg`.
- **Goal (owner, Nov 22 2026): a hardware-accurate ROM, but it does NOT need to run on a
  real Game Boy.** Follow the real hardware's rules so it behaves like a genuine cartridge
  (and is a fair test of Kernelcade's emulation):
  - Only write to VRAM during VBlank/HBlank; turn the LCD off only during VBlank.
  - Use OAM DMA (routine in HRAM) for sprites every frame.
  - No more than 10 sprites per scanline (bugs fly below the cloud: drops 8 + one bug 2 = 10).
  - Valid header (title, cartridge type, sizes, header checksum).
- **One build only:** no Nintendo logo in the header (Kernelcade's open-source boot ROM
  doesn't need it), so there's no logo/trademark gray area. A real Game Boy would refuse to
  boot it, and that's fine.
- **Testing:** CI assembles the ROM, then runs it in Kernelcade's SameBoy core headlessly,
  feeds scripted button presses, and saves screenshots. SameBoy is very accurate, so it
  catches code that breaks real-hardware rules.

## Build steps

1. ~~Shared repo + toolchain + "hello" ROM that boots in SameBoy (CI builds it).~~ Done.
2. ~~Title screen and Kip sprite.~~ Done.
3. ~~Cloud movement (D-pad, height) and water drops (A / B).~~ Done.
4. ~~Seeds with thirst meters, drying, sprout / wilt / flood rules.~~ Done.
5. ~~Sound effects and music.~~ Done.
6. ~~Stages and twists (sun, wind, crows, puddles), Story and Endless modes.~~ Done.
7. ~~Lab mode.~~ Done.
8. Polish (first pass done; still to do: play-test on the Nova for difficulty).
9. ~~Bundle into Kernelcade as the built-in Pocket game.~~ Done (Nov 22 2026). After a change here,
   run `tools/update_homebrew.sh` in the Kernelcade repo to copy the new ROM in.
10. ~~Rework into the growing-plant game (owner's idea).~~ Done on dev (Dec 5 2026). Next: play-test
    for difficulty (drying speed, wander odds and length, bug timing are in the StoryStages table
    and main.asm). Dec 5 2026: branching removed after the owner's first play (one bud only).

## Open questions

- ~~Assembly or C?~~ Assembly (RGBDS).
- ~~Cloud water?~~ Unlimited with a short cooldown (keep the first game relaxing).
- Final names: game title, mascot ("Kip" is a placeholder).
- Chapter 2 unlock code (placeholder "SILK-KIP-2") and how Kernelcade checks it.
- Shared-repo name.

## Shared across all the original games (owner, Nov 22 2026)

- One shared repo, one folder per game (pocket/, pocket-color/, 8-bit/, 16-bit-gen/,
  16-bit/), plus `shared/` for assets and tools.
- Kip stays recognisable on every console: a shared character sheet/style guide, and a
  signature **"voice"**: a short sound motif and a "pop" jingle, re-arranged for each
  console's sound chip (Game Boy pulse/wave/noise, NES, Genesis FM, SNES samples).
