"""Fill in the Pocket 32 cartridge header: title, codes and checksum.

Usage: python3 header.py game.gba "TITLE"
The logo area (bytes 0x04-0x9F) is checked to be empty and left that way.
The ROM is also padded to a whole number of kilobytes.
"""
import sys

path, title = sys.argv[1], sys.argv[2].upper()
rom = bytearray(open(path, 'rb').read())
assert not any(rom[0x04:0xA0]), 'logo area must stay empty'
rom[0xA0:0xAC] = title.encode('ascii')[:12].ljust(12, b'\0')
rom[0xAC:0xB0] = b'KPPE'   # game code: K(ettle) P(lanting) P(uzzle) E(nglish)
rom[0xB0:0xB2] = b'KF'     # maker code: Kettle Forge
rom[0xB2] = 0x96
# Header checksum: add bytes 0xA0..0xBC, then the result must make the total come out right.
total = sum(rom[0xA0:0xBD])
rom[0xBD] = (-(total + 0x19)) & 0xFF
while len(rom) % 1024:
    rom.append(0xFF)
open(path, 'wb').write(rom)
print(f'{path}: header OK, {len(rom)} bytes')
