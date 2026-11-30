# Instructions for AI coding agents (Claude, Gemini/Antigravity, Codex)

Read `README.md`, `shared/docs/RULES.md` and the game's `DESIGN.md` before changing anything.

1. Work on `dev` in small commits, never straight on `main`. CI must stay green (`gh run list`).
   Commit locally and push only when the owner says "push". A push to `dev` goes to all three:
   GitHub `dev`, the website's games and Kernelcade Dev (see README "Push rule").
   `main` only gets what the owner approves; Kernelcade Main picks up builds of `main`.
2. Everything must be ORIGINAL: no code, art, music, characters or names from existing games.
3. Tools must be permissively licensed (MIT, BSD, zlib, ISC, public domain/CC0). Never copy
   code from GPL/LGPL/MPL or non-commercial projects.
4. No Nintendo/Sega logos, trademarks or console names inside the games. Use Kernelcade's
   labels (Pocket, Pocket Color, 8-Bit, 16-Bit, 16-Bit GEN, Pocket 32).
5. Game Boy builds: `rgbfix -f hg` only (title + checksums), never `-v`/`-f l` (that inserts
   the Nintendo logo).
6. Follow real hardware rules (VRAM only during VBlank/LCD off, OAM via DMA, sprite limits).
7. Comment the code in plain English: the owner is learning from it.
8. Update the game's DESIGN.md (status) and the README table when something lands.
9. Kernel Drop stays an original **Pocket (Game Boy, DMG)** game: never turn it into a
   Pocket Color (GBC) game. No GBC-only registers, colour palettes or double speed.
