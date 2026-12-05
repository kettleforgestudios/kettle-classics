# Fields of Silk

The 8-Bit (NES) Alpha 2 remakes the earlier Pocket Color prototype as an original NROM cartridge. The prototype remains in repository history.

Kip restores one open 28 × 24 tile cornfield. Everything is done with the D-pad: step off green ground onto dry soil and silk starts trailing behind Kip automatically, then reconnect to green ground to grow an enclosed patch. (Before Dec 5 2026 you had to press A first; the owner asked for D-pad-only movement.) Hold B to backtrack along the silk. Select changes the soil contrast. Start pauses or retries after the field is cleared or all three chances are lost.

The weevil patrols for about 2½ seconds after silk is exposed. Its color and warning tone signal the start of pursuit. It then moves toward the first exposed tile at half its patrol pace. While patrolling it keeps a heading, turns now and then, and picks a new way the moment it is blocked. While hunting, if corn blocks both helpful directions it hugs the wall (corn on its right) until it is closer and the way ahead is open, so it gets out of dead ends and cups of corn. If it tries to move three times without budging, it drops its plan and takes any open side. If it cuts the silk, Kip returns to the anchor, loses one chance, and keeps finished patches. Restore 100% to clear the field.

Build with cc65 and Python 3: `make -C 8-bit/fields-of-silk`. The output is `fields-of-silk.nes`. It uses a 16 KiB PRG and 8 KiB CHR mapper-0 layout.
