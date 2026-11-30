# Kip's Parlor (GBC). Needs RGBDS 1.0.4 (MIT) and Python 3.
# Usage: make            (rgbasm, rgblink, rgbfix on PATH, or set RGBDS=path/)
RGBDS ?=
PYTHON ?= python3
ASM   := $(RGBDS)rgbasm
LINK  := $(RGBDS)rgblink
FIX   := $(RGBDS)rgbfix
SHARED := ../../shared/link
INC   := -I src -I $(SHARED)

OBJS := build/main.o build/video.o build/sound.o build/menu.o build/checkers.o \
        build/parlor.o build/reversi.o build/dots.o build/four.o build/link.o build/splash.o

kips-parlor.gbc: $(OBJS)
	$(LINK) -n kips-parlor.sym -m kips-parlor.map -o $@ $(OBJS)
	# -f hg: only the header checksum and global checksum. Never the logo.
	# -C: GBC only. -t: title in the header. -p 0: pad with zeros.
	$(FIX) -f hg -C -t "KIPS PARLOR" -p 0 $@

src/gfx.inc src/tiles.inc: art/make_gfx.py
	$(PYTHON) art/make_gfx.py

# The title picture: drawn in art/title_art.py, cut into tiles by make_title.py.
src/title.inc: art/make_title.py art/title_art.py
	$(PYTHON) art/make_title.py

build/splash.o: src/title.inc

build/%.o: src/%.asm src/hardware.inc src/game.inc src/parlor.inc src/tiles.inc src/gfx.inc $(SHARED)/link.inc | build
	$(ASM) -Wall $(INC) -o $@ $<

build/link.o: $(SHARED)/link.asm $(SHARED)/link.inc src/hardware.inc | build
	$(ASM) -Wall $(INC) -o $@ $<

build:
	mkdir -p build

clean:
	rm -rf build kips-parlor.gbc kips-parlor.sym kips-parlor.map src/gfx.inc src/tiles.inc src/title.inc

.PHONY: clean
