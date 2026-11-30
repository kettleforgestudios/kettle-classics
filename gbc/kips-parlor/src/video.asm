; Drawing helpers for Kip's Parlor: palettes, text, 2x2 pictures and sprites.
; Everything draws into the work-RAM buffers wMap / wAttr (see main.asm);
; the VBlank interrupt copies them to the screen.

INCLUDE "hardware.inc"
INCLUDE "tiles.inc"
INCLUDE "game.inc"

SECTION "Video vars", HRAM
hTextPal:: db   ; palette used by PrintAt and friends

SECTION "Video", ROM0

; LoadPalettes: write all 8 background and 2 sprite palettes (4 colours each).
LoadPalettes::
    ld a, $80               ; start at colour 0 and step forward after each write
    ldh [rBCPS], a
    ld hl, BgPalettes
    ld b, 8 * 4 * 2
.bg
    ld a, [hli]
    ldh [rBCPD], a
    dec b
    jr nz, .bg
    ld a, $80
    ldh [rOCPS], a
    ld b, 4 * 4 * 2
.obj
    ld a, [hli]
    ldh [rOCPD], a
    dec b
    jr nz, .obj
    ret

BgPalettes:
    ; 0 text: dark brown, mid brown, ember, cream
    rgb 5, 3, 2
    rgb 12, 8, 5
    rgb 28, 9, 4
    rgb 30, 28, 22
    ; 1 light square: tan
    rgb 26, 21, 14
    rgb 22, 17, 10
    rgb 18, 13, 7
    rgb 12, 8, 4
    ; 2 dark square (field green) with a red piece: red, dark red, gold crown
    rgb 7, 13, 6
    rgb 27, 6, 4
    rgb 15, 2, 2
    rgb 31, 25, 6
    ; 3 dark square with a gold piece: cream gold, tan, brown crown
    rgb 7, 13, 6
    rgb 31, 27, 14
    rgb 22, 16, 6
    rgb 13, 7, 2
    ; 4 highlighted square, red piece colours
    rgb 22, 21, 5
    rgb 27, 6, 4
    rgb 15, 2, 2
    rgb 31, 25, 6
    ; 5 highlighted square, gold piece colours
    rgb 22, 21, 5
    rgb 31, 27, 14
    rgb 22, 16, 6
    rgb 13, 7, 2
    ; 6 Kip: background, golden body, darker hull edge, face
    rgb 5, 3, 2
    rgb 31, 24, 6
    rgb 21, 12, 3
    rgb 4, 2, 1
    ; 7 picked menu line: gold text
    rgb 5, 3, 2
    rgb 12, 8, 5
    rgb 28, 9, 4
    rgb 31, 25, 6
ObjPalettes:
    ; 0 cursor (colour 0 is see-through for sprites)
    rgb 0, 0, 0
    rgb 31, 31, 20
    rgb 31, 25, 6
    rgb 31, 31, 24
    ; 1 spare
    rgb 0, 0, 0
    rgb 31, 24, 6
    rgb 21, 12, 3
    rgb 4, 2, 1
    ; 2 red disc (the same colours as background palette 2; colour 0 is see-through)
    rgb 0, 0, 0
    rgb 27, 6, 4
    rgb 15, 2, 2
    rgb 31, 25, 6
    ; 3 gold disc (as background palette 3)
    rgb 0, 0, 0
    rgb 31, 27, 14
    rgb 22, 16, 6
    rgb 13, 7, 2

; ClearScreen: fill the whole buffer with blank tiles in palette PAL_TEXT.
ClearScreen::
    ld hl, wMap
    ld bc, MAP_BYTES
    xor a
    call FillBytes
    ld hl, wAttr
    ld bc, MAP_BYTES
    xor a
    call FillBytes
    ; fall through
MarkChanged::
    ld a, 1
    ldh [hMapChanged], a
    ret

; MapAddr: b = x (0-19), c = y (0-17). Returns hl = that spot in wMap.
; The same spot in wAttr is MAP_BYTES further on.
MapAddr::
    ld h, 0
    ld l, c
    add hl, hl              ; y * 32
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, l
    add b
    ld l, a
    adc h
    sub l
    ld h, a
    push de
    ld de, wMap
    add hl, de
    pop de
    ret

; PutTile: b = x, c = y, a = tile, hTextPal = palette.
PutTile::
    push af
    call MapAddr
    pop af
    ld [hl], a
    ld de, MAP_BYTES
    add hl, de
    ldh a, [hTextPal]
    ld [hl], a
    jr MarkChanged

; PrintAt: b = x, c = y, de = text ending in STR_END, hTextPal = palette.
; Returns de just past the end marker, so texts can follow each other.
PrintAt::
    call MapAddr
.loop
    ld a, [de]
    inc de
    cp STR_END
    jr z, MarkChanged
    ld [hl], a
    push hl
    push de
    ld de, MAP_BYTES
    add hl, de
    ldh a, [hTextPal]
    ld [hl], a
    pop de
    pop hl
    inc hl
    jr .loop

; PrintLine: like PrintAt, then fills with spaces up to column 20, so it also
; wipes whatever was on that line before.
PrintLine::
    call PrintAt
    ld a, l                 ; hl points just past the last letter; find its column
    and 31
    ld b, a
.pad
    ld a, b
    cp 20
    jr nc, MarkChanged
    xor a
    ld [hl], a
    push hl
    ld de, MAP_BYTES
    add hl, de
    ldh a, [hTextPal]
    ld [hl], a
    pop hl
    inc hl
    inc b
    jr .pad

; ClearLine: c = row. Blanks the whole row (20 spots) in palette hTextPal.
ClearLine::
    ld b, 0
    ld de, EmptyText
    jr PrintLine
EmptyText:
    db STR_END

; PrintNum2: b = x, c = y, a = number 0-99. Two digits, leading space.
PrintNum2::
    push bc
    ld d, '0' - 1
.tens
    inc d
    sub 10
    jr nc, .tens
    add 10 + '0'
    ld e, a                 ; ones digit tile
    ld a, d
    cp '0'
    jr nz, .show
    ld a, ' '
.show
    pop bc
    push de
    call PutTile
    pop de
    inc b
    ld a, e
    jp PutTile

; Put2x2: b = x, c = y, a = first of 4 tiles (top-left, top-right, bottom-left,
; bottom-right), hTextPal = palette.
Put2x2::
    push bc
    push af
    call PutTile
    pop af
    pop bc
    inc a
    inc b
    push bc
    push af
    call PutTile
    pop af
    pop bc
    inc a
    dec b
    inc c
    push bc
    push af
    call PutTile
    pop af
    pop bc
    inc a
    inc b
    jp PutTile

; HideSprites: move all 40 sprites off screen.
HideSprites::
    ld hl, wShadowOAM
    ld bc, 160
    xor a
    jp FillBytes

; SetSprite: sprite number e (0-39) at screen pixel b = x, c = y, tile d,
; flags a (palette + flips).
SetSprite::
    push af
    ld a, e
    add a
    add a
    ld l, a
    ld h, HIGH(wShadowOAM)
    ld a, c
    add 16                  ; the hardware counts from 16 pixels above the screen...
    ld [hli], a
    ld a, b
    add 8                   ; ...and 8 pixels left of it
    ld [hli], a
    ld [hl], d
    inc hl
    pop af
    ld [hl], a
    ret

; ShowCursor: four corner sprites around the 16x16 square whose top-left pixel is
; b = x, c = y. Uses sprites 0-3.
ShowCursor::
    ld d, T_CURSOR
    ld e, 0
    xor a
    push bc
    call SetSprite          ; top-left
    pop bc
    ld a, b
    add 8
    ld b, a
    ld e, 1
    ld a, OAMF_XFLIP
    push bc
    call SetSprite          ; top-right
    pop bc
    ld a, c
    add 8
    ld c, a
    ld e, 3
    ld a, OAMF_XFLIP | OAMF_YFLIP
    push bc
    call SetSprite          ; bottom-right
    pop bc
    ld a, b
    sub 8
    ld b, a
    ld e, 2
    ld a, OAMF_YFLIP
    jp SetSprite            ; bottom-left

; HideCursor: sprites 0-3 off screen.
HideCursor::
    ld hl, wShadowOAM
    ld bc, 16
    xor a
    jp FillBytes
