; Kip's Parlor: four classic two-player games hosted by Kip, for the GBC.
; Original Kettle Forge Studios game. This file: start-up, the main loop,
; the VBlank interrupt, the joypad and random numbers.

INCLUDE "hardware.inc"
INCLUDE "tiles.inc"
INCLUDE "game.inc"

; --- Interrupt vectors: the CPU jumps here when an interrupt fires ---
SECTION "VBlank vector", ROM0[$40]
    jp VBlankHandler
SECTION "Serial vector", ROM0[$58]
    jp SerialHandler        ; in shared/link/link.asm

; --- Cartridge header: rgbfix fills in the title and checksums ---
SECTION "Header", ROM0[$100]
    nop
    jp Boot
    ds $150 - @, 0

; --- Variables in fast HRAM ---
SECTION "Main HRAM", HRAM
hVBlankDone:: db   ; set by the VBlank interrupt, cleared by WaitVBlank
hMapDirty::   db   ; 1 = copy the screen buffers to video memory at the next VBlank
hMapChanged:: db   ; 1 = drawing code changed the buffers this frame
hHeld::       db   ; buttons held down now (see PADF_* in hardware.inc)
hPressed::    db   ; buttons that went down this frame
hDirs::       db   ; D-pad presses to act on this frame, with auto-repeat
hRepeat:      db   ; frames until the held D-pad repeats
hRand::       db   ; random number state
hState::      db   ; which screen we're on (STATE_* in game.inc)

; --- Screen buffers in work RAM ---
; We draw the screen here, then the GBC's video DMA copies it into video memory in
; one go during VBlank. That's much faster than writing video memory byte by byte,
; and it means drawing code never has to wait for VBlank.
SECTION "Shadow OAM", WRAM0, ALIGN[8]
wShadowOAM::  ds 160       ; 40 sprites x 4 bytes, copied to the real sprite table every VBlank

SECTION "Screen buffers", WRAM0, ALIGN[8]
wMap::        ds MAP_BYTES ; which tile is in each spot: 32 per row x 18 rows (only 20 show)
wAttr::       ds MAP_BYTES ; each spot's palette (bits 0-2) and flip bits

SECTION "Boot", ROM0
Boot:
    di
    ld sp, $E000            ; the stack grows down from the top of work RAM

    ; Work RAM and HRAM start out holding random junk on real hardware: clear them,
    ; so every variable starts at 0. (Done before any "call", which uses the stack.)
    ld hl, $C000
    ld bc, $2000
.clearWram
    xor a
    ld [hli], a
    dec bc
    ld a, b
    or c
    jr nz, .clearWram
    ld hl, $FF80
    ld c, $7F
.clearHram
    ld [hli], a
    dec c
    jr nz, .clearHram

    ; Screen off, so we can fill video memory freely.
    call LCDOff

    ; Tile pictures into video memory bank 0.
    xor a
    ldh [rVBK], a
    ld hl, $8000
    ld de, Tiles
    ld bc, TilesEnd - Tiles
    call CopyBytes

    ; The title picture's own tiles go into video memory bank 1 (splash.asm).
    call LoadTitleTiles

    ; Clear the background map (bank 0) and its attributes (bank 1).
    ld hl, $9800
    ld bc, $400
    xor a
    call FillBytes
    ld a, 1
    ldh [rVBK], a
    ld hl, $9800
    ld bc, $400
    xor a
    call FillBytes
    xor a
    ldh [rVBK], a

    ; Colours, the sprite-copy routine, empty sprites, clear buffers.
    call LoadPalettes
    ld hl, hOAMDMA
    ld de, OAMDMACode
    ld bc, OAMDMACodeEnd - OAMDMACode
    call CopyBytes
    call HideSprites
    xor a
    ldh [hMapDirty], a
    ldh [hMapChanged], a
    ldh [hHeld], a
    ldh [hRepeat], a
    ldh [rSCX], a
    ldh [rSCY], a
    ld [wLinkRole], a       ; link off
    ldh a, [rDIV]
    or 1
    ldh [hRand], a

    call SoundInit

    ; First screen: the title picture (Start goes on to the game menu).
    ld a, STATE_SPLASH
    call SetState
    ; Copy the first screen now, while the screen is still off.
    call PushBuffersNow

    ld a, LCDCF_ON | LCDCF_BLK01 | LCDCF_OBJON | LCDCF_BGON
    ldh [rLCDC], a

    ; Allow the VBlank and link interrupts.
    xor a
    ldh [rIF], a
    ld a, IEF_VBLANK | IEF_SERIAL
    ldh [rIE], a
    ei

MainLoop:
    call WaitVBlank
    call ReadPad
    call LinkTick
    call SoundTick
    call RunState
    ; Only now, with this frame's drawing finished, ask for the buffers to be copied.
    ldh a, [hMapChanged]
    and a
    jr z, MainLoop
    xor a
    ldh [hMapChanged], a
    inc a
    ldh [hMapDirty], a
    jr MainLoop

; SetState: a = new STATE_*. Runs that screen's "enter" code (which draws it).
SetState::
    ldh [hState], a
    ld hl, StateEnter
    jr CallFromTable

; RunState: runs this frame's update for the current screen.
RunState:
    ldh a, [hState]
    ld hl, StateUpdate
    ; fall through

; CallFromTable: hl = table of routine addresses, a = entry number. Jumps there;
; the routine's "ret" returns to whoever called us.
CallFromTable::
    add a
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ld a, [hli]
    ld h, [hl]
    ld l, a
    jp hl

StateEnter:
    dw TitleEnter, ModeEnter, LinkWaitEnter, CheckersEnter, ReversiEnter, DotsEnter, FourEnter
    dw SplashEnter
StateUpdate:
    dw TitleUpdate, ModeUpdate, LinkWaitUpdate, CheckersUpdate, ReversiUpdate, DotsUpdate, FourUpdate
    dw SplashUpdate

; --- VBlank: the screen has finished drawing, so video memory is free for ~1 ms ---
VBlankHandler:
    push af
    push bc
    push de
    push hl
    call hOAMDMA            ; sprites
    ldh a, [hMapDirty]
    and a
    jr z, .done
    xor a
    ldh [hMapDirty], a
    call PushBuffers
.done
    ld a, 1
    ldh [hVBlankDone], a
    pop hl
    pop de
    pop bc
    pop af
    reti

; PushBuffers: copy wMap to the tile map (bank 0) and wAttr to the attributes
; (bank 1) with the GBC's general-purpose video DMA. The CPU waits while it runs,
; about 0.55 ms for both: well inside VBlank.
PushBuffersNow::
PushBuffers:
    xor a
    ldh [rVBK], a
    ld a, HIGH(wMap)
    ldh [rHDMA1], a
    ld a, LOW(wMap)
    ldh [rHDMA2], a
    ld a, HIGH($9800)
    ldh [rHDMA3], a
    ld a, LOW($9800)
    ldh [rHDMA4], a
    ld a, MAP_BYTES / 16 - 1
    ldh [rHDMA5], a         ; bit 7 clear: copy it all right now
    ld a, 1
    ldh [rVBK], a
    ld a, HIGH(wAttr)
    ldh [rHDMA1], a
    ld a, LOW(wAttr)
    ldh [rHDMA2], a
    ld a, HIGH($9800)
    ldh [rHDMA3], a
    ld a, LOW($9800)
    ldh [rHDMA4], a
    ld a, MAP_BYTES / 16 - 1
    ldh [rHDMA5], a
    xor a
    ldh [rVBK], a
    ret

; The sprite-copy routine. It must run from HRAM, because while OAM DMA runs
; the CPU can only reach HRAM. Boot copies it to hOAMDMA.
OAMDMACode:
    ld a, HIGH(wShadowOAM)
    ldh [rDMA], a
    ld a, 40                ; wait 160 cycles for the copy to finish
.wait
    dec a
    jr nz, .wait
    ret
OAMDMACodeEnd:

; WaitVBlank: sleep until the next VBlank interrupt has run.
WaitVBlank::
    xor a
    ldh [hVBlankDone], a
.sleep
    halt                    ; wakes on any interrupt (VBlank or link)
    ldh a, [hVBlankDone]
    and a
    jr z, .sleep
    ret

; LCDOff: turn the screen off, waiting for VBlank first (turning it off mid-frame
; can damage original hardware).
LCDOff::
    ldh a, [rLCDC]
    bit 7, a
    ret z
.wait
    ldh a, [rLY]
    cp 144
    jr c, .wait
    xor a
    ldh [rLCDC], a
    ret

; ReadPad: read the joypad into hHeld, hPressed and hDirs.
ReadPad:
    ld a, $20               ; select the D-pad
    ldh [rP1], a
    ldh a, [rP1]
    ldh a, [rP1]            ; read twice to let the lines settle
    cpl                     ; the hardware uses 0 = pressed; flip it
    and $0F
    ld b, a
    ld a, $10               ; select the buttons
    ldh [rP1], a
    ldh a, [rP1]
    ldh a, [rP1]
    ldh a, [rP1]
    cpl
    and $0F
    swap a
    or b
    ld b, a
    ld a, $30               ; deselect both
    ldh [rP1], a
    ldh a, [hHeld]          ; pressed = held now, but not last frame
    xor b
    and b
    ldh [hPressed], a
    ld a, b
    ldh [hHeld], a
    ; D-pad auto-repeat: act on a new press at once, then after 15 frames every 5.
    and $0F
    jr z, .noDir
    ldh a, [hPressed]
    and $0F
    jr z, .holding
    ldh [hDirs], a
    ld a, 15
    ldh [hRepeat], a
    ret
.holding
    ld hl, hRepeat
    dec [hl]
    jr nz, .noDir
    ld [hl], 5
    ldh a, [hHeld]
    and $0F
    ldh [hDirs], a
    ret
.noDir
    xor a
    ldh [hDirs], a
    ret

; Random: returns a random-ish byte in a. Mixes a simple counter with the
; hardware divider, which depends on exactly when the player pressed buttons.
Random::
    push bc
    ldh a, [hRand]
    ld b, a
    add a                   ; a * 5 + 1
    add a
    add b
    inc a
    ld b, a
    ldh a, [rDIV]
    xor b
    ldh [hRand], a
    pop bc
    ret

; CopyBytes: copy bc bytes from de to hl.
CopyBytes::
    ld a, [de]
    inc de
    ld [hli], a
    dec bc
    ld a, b
    or c
    jr nz, CopyBytes
    ret

; FillBytes: write a into bc bytes starting at hl.
FillBytes::
    ld d, a
.loop
    ld a, d
    ld [hli], a
    dec bc
    ld a, b
    or c
    jr nz, .loop
    ret

; Room in HRAM for the sprite-copy routine (defined above, so its size is known).
SECTION "OAM DMA in HRAM", HRAM
hOAMDMA::     ds OAMDMACodeEnd - OAMDMACode

SECTION "Graphics", ROM0
INCLUDE "gfx.inc"
