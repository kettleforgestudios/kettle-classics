; The title screen: the cozy parlor picture, with PRESS START blinking.
; Start (or A) goes on to the game menu.
;
; The picture has its own 183 tiles. They live in video memory bank 1 (the
; GBC has two banks of tiles), so they never get in the way of the game's own
; tiles in bank 0. Attribute bit 3 tells each spot to take its tile from bank 1.
; The picture also has its own 8 colour palettes; the game's palettes go back
; in when we leave.

INCLUDE "hardware.inc"
INCLUDE "game.inc"

DEF LCD_ON_FLAGS EQU LCDCF_ON | LCDCF_BLK01 | LCDCF_OBJON | LCDCF_BGON
DEF BLINK_ROWS   EQU 2      ; PRESS START takes up two tile rows

SECTION "Splash vars", WRAM0
wSplashTimer: db            ; counts frames; bit 5 = PRESS START showing or not
wSplashShown: db            ; what's on screen now (0 or 32), so we only redraw on a change

SECTION "Title picture", ROMX
INCLUDE "title.inc"         ; made by art/make_title.py

SECTION "Splash", ROM0

; LoadTitleTiles: copy the picture's tiles into video bank 1. Only while the
; screen is off (Boot calls it once).
LoadTitleTiles::
    ld a, 1
    ldh [rVBK], a
    ld hl, $8000
    ld de, TitleTiles
    ld bc, TitleTilesEnd - TitleTiles
    call CopyBytes
    xor a
    ldh [rVBK], a
    ret

; SplashEnter: show the picture. Palettes can only be changed safely with the
; screen off (or in VBlank), so the screen goes off for a moment.
SplashEnter::
    ldh a, [rLCDC]
    push af                 ; remember whether the screen was on
    call LCDOff
    call HideSprites
    ; The picture's palettes.
    ld a, $80               ; start at colour 0 and step forward after each write
    ldh [rBCPS], a
    ld hl, TitlePalettes
    ld b, 8 * 4 * 2
.pal
    ld a, [hli]
    ldh [rBCPD], a
    dec b
    jr nz, .pal
    ; The whole map and its attributes.
    ld hl, wMap
    ld de, TitleMap
    ld c, 18
    call CopyRows
    ld hl, wAttr
    ld de, TitleAttr
    ld c, 18
    call CopyRows
    xor a
    ld [wSplashTimer], a
    ld [wSplashShown], a    ; PRESS START is showing
    call PushBuffersNow
    pop af
    bit 7, a
    ret z                   ; the screen was off (start-up): Boot turns it on
    ld a, LCD_ON_FLAGS
    ldh [rLCDC], a
    ret

; SplashUpdate: blink PRESS START; Start or A moves on to the game menu.
SplashUpdate::
    ldh a, [hPressed]
    and PADF_START | PADF_A
    jr nz, .go
    ld hl, wSplashTimer
    inc [hl]
    ld a, [hl]
    and %00100000           ; on for 32 frames, off for 32
    ld hl, wSplashShown
    cp [hl]
    ret z                   ; no change
    ld [hl], a
    and a
    jr z, .on
    ; Off: the rows without the words.
    ld hl, wMap + TITLE_BLINK_ROW * 32
    ld de, TitleOffMap
    ld c, BLINK_ROWS
    call CopyRows
    ld hl, wAttr + TITLE_BLINK_ROW * 32
    ld de, TitleOffAttr
    jr .finish
.on
    ld hl, wMap + TITLE_BLINK_ROW * 32
    ld de, TitleMap + TITLE_BLINK_ROW * 20
    ld c, BLINK_ROWS
    call CopyRows
    ld hl, wAttr + TITLE_BLINK_ROW * 32
    ld de, TitleAttr + TITLE_BLINK_ROW * 20
.finish
    ld c, BLINK_ROWS
    call CopyRows
    jp MarkChanged

.go
    ld a, SFX_SELECT
    call PlaySfx
    ; Screen off, the game's own palettes back, draw the menu, screen on.
    call LCDOff
    call LoadPalettes
    ld a, STATE_TITLE
    call SetState
    call PushBuffersNow
    xor a
    ldh [hMapChanged], a    ; already copied
    ld a, LCD_ON_FLAGS
    ldh [rLCDC], a
    ret

; CopyRows: copy c rows of 20 bytes from de into a 32-wide buffer at hl.
CopyRows:
.row
    ld b, 20
.col
    ld a, [de]
    inc de
    ld [hli], a
    dec b
    jr nz, .col
    ld a, l                 ; skip the 12 spots of each row that are off-screen
    add 12
    ld l, a
    adc h
    sub l
    ld h, a
    dec c
    jr nz, .row
    ret
