# Kip's Parlor: design doc (draft)

Original Kettle Forge Studios game for the **GBC**. Working title. It is the Pocket Color (GBC)
chapter. *Seed Room* (Planting Puzzle), the earlier Pocket Color game, moved to Pocket 32 on
Dec 4 2026 (owner's choice: one game per system).

Kip hosts a parlor of four classic two-player games. Every game can be played against Kip
(the computer), by two players taking turns on one device, or by two players over the link
port. In link play each move is one tiny message, so Kernelcade can later carry the same
messages over LoRa radio (Meshtastic) instead of a cable. See `shared/link/LINK.md`.

Status (Nov 29 2026): **all four games playable** on `dev`: Checkers, Reversi, Dots and boxes
and Four in a row, each vs Kip, 2 players and link (host/join), plus the Lab. All four were merged
to `main` on Nov 29. Nov 30 on `dev`: a title picture (owner approved the cozy board-game parlor
look), the falling disc in Four in a row, and clearer lines in Dots and boxes.

## Title screen

The game opens on a picture: a cozy board-game parlor with striped-wood panelling, the bold
KIP'S PARLOR logo, Kip in a knitted red scarf, and a wooden table with a checkerboard and a Four
in a row board. PRESS START blinks (32 frames on, 32 off); Start or A opens the game menu.
The picture is drawn in code (`art/title_art.py`) and cut into GBC tiles by `art/make_title.py`:
183 tiles in video bank 1 (so the game's own tiles in bank 0 are untouched) and 8 palettes of
its own, swapped back to the game's palettes (screen briefly off) when you press Start. Every
8x8 tile uses at most 4 colours, so the art is kept simple enough that nothing gets recoloured.

## Games

| Game | Status | Notes |
|---|---|---|
| Checkers | playable | 8x8 English rules: forced jumps, multi-jumps, kings, crowning ends the turn, 50-each draw rule |
| Reversi | playable | 8x8, flip what you trap; no move = pass; both stuck = most discs wins. Your legal squares light up |
| Dots and boxes | playable | 6x6 dots, 5x5 boxes; finishing a box gives another turn; most boxes wins |
| Four in a row | playable | 7 columns x 6 rows; four in a line wins, full board draws. Our own name for the game; never call it by a brand name |

## Controls (Checkers)

- **D-pad:** move the cursor (holding repeats).
- **A:** pick a piece that can move, then pick where it goes (lit squares).
- **B:** drop the picked piece (not in the middle of a multi-jump).
- **Select:** hints on/off: lights every piece that can move.
- **Start:** pause menu (Resume / Quit).
- Menus: D-pad and A, B goes back. **Select on the mode menu** opens the hidden Lab.

## Controls (the other three)

- **Reversi:** D-pad moves the cursor, A places a disc on a lit square.
- **Dots and boxes:** the cursor sits on a line. Left/right jumps to the next line of the same
  kind; up/down swaps between an across line and the up-and-down line beside it. A draws it.
  Free lines show as faint dotted guides, drawn lines are thick and solid in the drawer's colour,
  and a bright blinking bar marks the free line under the cursor.
- **Four in a row:** left/right moves the disc over the columns, A drops it. The disc falls as
  a sprite, speeding up as it goes (gravity), then bounces a little when it lands. The Lab skips
  the fall so test games stay quick.
- **Start:** pause menu in every game.

## Kip, the computer player

Kip tries every legal hop on a copy of the board and scores it: +40 for a jump, +30 for being
crowned, -45 if the moved piece can be jumped right after, -6 for moving a man off the back
row, plus 0-15 luck. Simple, but Kip won't give pieces away and takes what you leave hanging.
Kip waits 40 frames before each hop so you can follow the move.

- **Reversi:** each legal square scores 100 + a square table (corners +60, the squares next to
  a corner -25 to -30) + 2 per disc flipped + 0-7 luck.
- **Dots and boxes:** each free line scores 64, +80 per box it finishes, -30 per box it leaves
  with three sides (a gift), + 0-7 luck. Kip doesn't count chains yet.
- **Four in a row:** a winning drop first, then blocking yours; otherwise favours the middle and
  longer runs, and avoids a drop that lets you win on top of it.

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
  art/title_art.py  the title picture, drawn in code
  art/make_title.py cuts the picture into tiles and palettes; writes src/title.inc
  src/splash.asm    the title picture screen (PRESS START)
  src/main.asm      start-up, main loop, VBlank, joypad, random numbers
  src/video.asm     palettes, text and tile drawing into the screen buffers, sprites
  src/sound.asm     sound effects, Kip's motif and the POP jingle
  src/menu.asm      title, mode menu, link waiting screen
  src/checkers.asm  rules, Kip, drawing, link moves (its own turn handling, written first)
  src/parlor.asm    turn rules shared by the other three: who moves, status line, pause, game over
  src/reversi.asm   Reversi
  src/dots.asm      Dots and boxes
  src/four.asm      Four in a row
shared/link/        the shared link code and message format (LINK.md)
tools/gbtest/gbctest.c, run-gbc.sh   headless tests in SameBoy, including two linked consoles
```

Build: `make -C gbc/kips-parlor RGBDS=/path/to/rgbds/` → `kips-parlor.gbc`.
Test: `SAMEBOY=/path/to/SameBoy RGBDS=/path/to/rgbds/ tools/gbtest/run-gbc.sh`.

## Open questions for the owner

- Final title, and how the parlor fits Kip's story (the GBC chapter is "field").
- Kip's portrait: the 16x16 kernel face is a placeholder.
- Rematch in link play (the REMATCH message is reserved but not used yet).
