# Kip's Parlor: design doc (draft)

Original Kettle Forge Studios game for the **GBC**. Working title. It will replace *Seed Room*
as the GBC chapter once it runs well and the owner says so (Seed Room stays until then).

Kip hosts a parlor of four classic two-player games. Every game can be played against Kip
(the computer), by two players taking turns on one device, or by two players over the link
port. In link play each move is one tiny message, so Kernelcade can later carry the same
messages over LoRa radio (Meshtastic) instead of a cable. See `shared/link/LINK.md`.

Status (Nov 29 2026): **scaffold**. Title, game menu, mode menu, link waiting screen and
**Checkers** are playable: vs Kip, 2 players and link (host/join). The other three games show
"COMING SOON" on the menu. Not pushed or built in CI yet.

## Games

| Game | Status | Notes |
|---|---|---|
| Checkers | playable | 8x8 English rules: forced jumps, multi-jumps, kings, crowning ends the turn, 50-each draw rule |
| Reversi | planned | board and link format ready (`A` = square, `$FF` = pass) |
| Dots and boxes | planned | `A` = line number |
| Four in a row | planned | `A` = column. Our own name for the game; never call it by a brand name |

## Controls (Checkers)

- **D-pad:** move the cursor (holding repeats).
- **A:** pick a piece that can move, then pick where it goes (lit squares).
- **B:** drop the picked piece (not in the middle of a multi-jump).
- **Select:** hints on/off: lights every piece that can move.
- **Start:** pause menu (Resume / Quit).
- Menus: D-pad and A, B goes back. **Select on the mode menu** opens the hidden Lab.

## Kip, the computer player

Kip tries every legal hop on a copy of the board and scores it: +40 for a jump, +30 for being
crowned, -45 if the moved piece can be jumped right after, -6 for moving a man off the back
row, plus 0-15 luck. Simple, but Kip won't give pieces away and takes what you leave hanging.
Kip waits 40 frames before each hop so you can follow the move.

## Link play

The host plays Red and moves first; the guest plays Gold and sees the board turned around so
their pieces are at the bottom. Each hop is one MOVE message (from, to; `$80` on `to` = "I
jump again"), and the receiver checks it against its own list of legal moves. A partner who
quits sends QUIT. Code: `shared/link/link.asm`, shared with future games.

## GBC showcase

- The whole screen is drawn into work RAM and copied to video memory by the GBC's
  general-purpose video DMA during VBlank (about 0.55 ms for map and attributes), so drawing
  code never waits on the screen.
- 8 background palettes: the same piece tiles show as red or gold, plain or highlighted, by
  palette alone.
- 2.5D plan for Kernelcade: board plane, pieces, cursor sprites, and the side panel/HUD are
  separate (background squares vs piece tiles vs sprites vs panel columns 16-19).

## Lab (hidden)

Select on the mode menu: Kip plays both sides at full speed, forever, counting finished games
(`wLabGames`). The test script checks games keep finishing. To do: build/test ID on screen,
button test page, and a compile-time switch to leave the Lab out of public builds.

## Hardware care

- Video memory is only written by video DMA in VBlank or with the screen off.
- Sprites go through OAM DMA from a shadow copy, every VBlank.
- Header made with `rgbfix -f hg -C` (checksums, GBC only); the logo area stays empty.

## Files

```
gbc/kips-parlor/
  art/make_gfx.py   draws the font, pieces, Kip and cursor; writes src/gfx.inc and src/tiles.inc
  src/main.asm      start-up, main loop, VBlank, joypad, random numbers
  src/video.asm     palettes, text and tile drawing into the screen buffers, sprites
  src/sound.asm     sound effects, Kip's motif and the POP jingle
  src/menu.asm      title, mode menu, link waiting screen
  src/checkers.asm  rules, Kip, drawing, link moves
shared/link/        the shared link code and message format (LINK.md)
tools/gbtest/gbctest.c, run-gbc.sh   headless tests in SameBoy, including two linked consoles
```

Build: `make -C gbc/kips-parlor RGBDS=/path/to/rgbds/` → `kips-parlor.gbc`.
Test: `SAMEBOY=/path/to/SameBoy RGBDS=/path/to/rgbds/ tools/gbtest/run-gbc.sh`.

## Open questions for the owner

- Final title, and how the parlor fits Kip's story (the GBC chapter is "field").
- Kip's portrait: the 16x16 kernel face is a placeholder.
- Rematch in link play (the REMATCH message is reserved but not used yet).
