# Planting Puzzle for Pocket 32.
# Needs clang and ld.lld (LLVM, Apache-2.0 with LLVM exception) and Python 3.
# No other kit or library: the game talks to the hardware directly.
CLANG   ?= clang
LLD     ?= ld.lld
OBJCOPY ?= llvm-objcopy
PYTHON  ?= python3
BUILD   ?= 0

TARGET  := --target=armv4t-none-eabi -mcpu=arm7tdmi -mfloat-abi=soft
CFLAGS  := $(TARGET) -mthumb -O2 -std=c11 -Wall -Wextra -ffreestanding -fno-builtin -nostdlib \
           -ffunction-sections -fdata-sections -DGAME_BUILD=$(BUILD)

planting-puzzle.gba: planting-puzzle.elf header.py
	$(OBJCOPY) -O binary $< $@
	$(PYTHON) header.py $@ "PLANTPUZZLE"

planting-puzzle.elf: crt0.o main.o gba.ld
	$(LLD) -T gba.ld --gc-sections -o $@ crt0.o main.o

crt0.o: crt0.s
	$(CLANG) $(TARGET) -c -o $@ $<

main.o: main.c art.h
	$(CLANG) $(CFLAGS) -c -o $@ $<

art.h: art.py level.py
	$(PYTHON) art.py

clean:
	rm -f *.o *.elf *.gba art.h level.txt

.PHONY: clean
