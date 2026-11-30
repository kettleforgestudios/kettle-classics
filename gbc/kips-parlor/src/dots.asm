; Dots and boxes for Kip's Parlor (a classic public-domain pencil-and-paper game).
;
; Rules: a 6x6 grid of dots makes 5x5 boxes. Players take turns drawing one
; line between two dots next to each other. Whoever draws the fourth side of a
; box claims it and must draw again. When all 60 lines are drawn, whoever has
; more boxes wins (25 boxes, so there is always a winner).
;
; Lines are numbered 0-59:
;   across ("horizontal"): 0-29,  line = row * 5 + column   (rows 0-5, columns 0-4)
;   up and down ("vertical"): 30-59, line = 30 + row * 6 + column (rows 0-4, columns 0-5)
; Boxes are numbered 0-24 (box = row * 5 + column). In link play each move is
; one MOVE message: A = the line (0-59), B = 0.
;
; On screen each dot is 3 tiles from the next: dot (row, column) sits at
; x = 3 * column, y = 1 + 3 * row. The line between two dots fills the two tiles
; between them, and a claimed box shows a disc in the 2x2 space inside.

INCLUDE "hardware.inc"
INCLUDE "tiles.inc"
INCLUDE "game.inc"
INCLUDE "link.inc"
INCLUDE "parlor.inc"

DEF LINES   EQU 60
DEF BOXES   EQU 25
DEF VLINE0  EQU 30          ; the first up-and-down line
DEF NONE    EQU $FF
DEF GRID    EQU 10          ; the cursor's grid runs 0-10 each way (see MoveCursor)

SECTION "Dots board", WRAMX, ALIGN[8]
wDLine:    ds LINES         ; 0 = not drawn yet, or RED / GOLD (who drew it)
SECTION "Dots boxes", WRAMX, ALIGN[8]
wDBox:     ds BOXES         ; 0 = nobody's yet, or RED / GOLD
SECTION "Dots vars", WRAMX
wDDrawn:   db               ; how many lines are drawn
wDLast:    db               ; the last line drawn (lit up), or NONE
wDMove:    db               ; the line being drawn
wDGot:     db               ; boxes claimed by this move
wDCurX:    db               ; cursor on the 0-10 grid (see MoveCursor)
wDCurY:    db
wDCurRight: db              ; 1 = up/down from an across line goes right, not left
wDBlink:   db               ; counts frames, so the bar over the cursor's line blinks
wDI:       db               ; loop counters and Kip's working space
wDBest:    db
wDBestLine: db
wDStart:   db

SECTION "Dots", ROMX

; ===========================================================================
; Starting a game

DotsEnter::
    call HideSprites
    ld hl, wDLine
    ld bc, LINES
    xor a
    call FillBytes
    ld hl, wDBox
    ld bc, BOXES
    xor a
    call FillBytes
    xor a
    ld [wDDrawn], a
    ld [wDCurRight], a
    ld a, NONE
    ld [wDLast], a
    ld a, 5                 ; cursor starts on the top line of the middle box
    ld [wDCurX], a
    ld a, 4
    ld [wDCurY], a
    ld a, RED
    ld [wPTurn], a
    ld a, STATE_DOTS
    ld [wPState], a
    ld a, LOW(DotsDrawAll)
    ld [wPDrawAll], a
    ld a, HIGH(DotsDrawAll)
    ld [wPDrawAll + 1], a
    call ClearScreen
    ld de, TxtDotsTitle
    call PDrawFrame
    ; fall through

BeginTurn:
    call PStartTurn
    jp DotsDrawAll

; ===========================================================================
; Every frame

DotsUpdate::
    ld a, [wPPhase]
    cp PH_HUMAN             ; the cursor's bar only shows while a player here picks
    call nz, HideBar
    ld a, [wPPhase]
    ld hl, PhaseTable
    jp CallFromTable
PhaseTable:
    dw HumanTurn, KipTurn, RemoteTurn, POverUpdate, PPauseUpdate

; --- a player on this device: move the cursor, A draws the line ---
HumanTurn:
    call PCheckQuit
    ret c
    ldh a, [hPressed]
    bit PADB_START, a
    jp nz, POpenPause
    call MoveCursor
    ldh a, [hPressed]
    bit PADB_A, a
    jp z, ShowLineCursor
    call CursorLine
    ld [wDMove], a
    ld l, a
    ld h, HIGH(wDLine)
    ld a, [hl]
    and a
    jr nz, .refuse
    call HideCursor
    ld a, [wDMove]
    jp DrawLine
.refuse
    ld a, SFX_BAD
    call PlaySfx
    ld hl, TxtTaken
    call PSetStatus
    call PDrawStatus
    jp ShowLineCursor

; --- Kip's turn ---
KipTurn:
    call PKipReady
    ret nz
    call ChooseKipLine
    jp DrawLine

; --- the link partner's turn ---
RemoteTurn:
    call PRemoteWait
    ret nc
    ld a, b                 ; never trust a move without checking it
    cp LINES
    jp nc, PLinkError
    ld l, a
    ld h, HIGH(wDLine)
    ld a, [hl]
    and a
    jp nz, PLinkError
    ld a, l
    jp DrawLine

; ===========================================================================
; Making a move (the same for a player, Kip, or the link partner)

; DrawLine: a = a line that isn't drawn yet. Draws it, claims any box it
; finishes, then either the same side goes again or it's the other side's turn.
DrawLine:
    ld [wDMove], a
    ld [wDLast], a
    call HideBar            ; (this wipes a, so load the line again)
    ld a, [wDMove]
    ld b, a                 ; tell the link partner, if this side is ours
    ld c, 0
    call PSendMove
    ld a, [wDMove]
    ld l, a
    ld h, HIGH(wDLine)
    ld a, [wPTurn]
    ld [hl], a
    ld hl, wDDrawn
    inc [hl]
    ; did it finish a box? (only the two boxes next to it can change)
    xor a
    ld [wDGot], a
    ld a, [wDMove]
    call LineBoxes          ; d, e = the boxes either side (or NONE)
    ld a, d
    call ClaimIfDone
    ld a, e
    call ClaimIfDone
    ld a, [wDGot]
    and a
    jr z, .noBox
    ld a, SFX_CAPTURE
    call PlaySfx
    jr .checkEnd
.noBox
    ld a, SFX_MOVE
    call PlaySfx
    call PSwapTurn
.checkEnd
    ld a, [wDDrawn]
    cp LINES
    jp nz, BeginTurn
    ; every line drawn: more boxes wins
    call CountBoxes
    ld a, b
    cp c
    ld a, RED
    jr nc, .over
    ld a, GOLD
.over
    jp PGameOver

; ClaimIfDone: a = a box (or NONE). If all four sides are drawn and nobody owns
; it yet, it goes to whoever's turn it is. Keeps d and e.
ClaimIfDone:
    cp NONE
    ret z
    ld c, a
    call SidesDrawn
    cp 4
    ret nz
    ld a, c
    ld l, a
    ld h, HIGH(wDBox)
    ld a, [hl]
    and a
    ret nz
    ld a, [wPTurn]
    ld [hl], a
    ld hl, wDGot
    inc [hl]
    ret

; ===========================================================================
; Board lookups

; SidesDrawn: a = box. Returns a = how many of its four sides are drawn.
; Keeps c, d and e.
SidesDrawn:
    add a                   ; 4 bytes per box in BoxSides
    add a
    ld hl, BoxSides
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ld b, 4
    push de
    ld e, 0
.side
    ld a, [hli]
    push hl
    ld l, a
    ld h, HIGH(wDLine)
    ld a, [hl]
    pop hl
    and a
    jr z, .open
    inc e
.open
    dec b
    jr nz, .side
    ld a, e
    pop de
    ret

; LineBoxes: a = line. Returns d, e = the boxes on either side (NONE past the edge).
LineBoxes:
    add a
    ld hl, LineBoxTable
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ld a, [hli]
    ld d, a
    ld e, [hl]
    ret

; The four lines around each box: top, bottom, left, right.
BoxSides:
FOR YY, 5
    FOR XX, 5
        db YY * 5 + XX, (YY + 1) * 5 + XX, VLINE0 + YY * 6 + XX, VLINE0 + YY * 6 + XX + 1
    ENDR
ENDR

; The two boxes next to each line.
LineBoxTable:
FOR YY, 6                    ; across lines: the box above, then below
    FOR XX, 5
        IF YY > 0
            db (YY - 1) * 5 + XX
        ELSE
            db NONE
        ENDC
        IF YY < 5
            db YY * 5 + XX
        ELSE
            db NONE
        ENDC
    ENDR
ENDR
FOR YY, 5                    ; up-and-down lines: the box to the left, then right
    FOR XX, 6
        IF XX > 0
            db YY * 5 + XX - 1
        ELSE
            db NONE
        ENDC
        IF XX < 5
            db YY * 5 + XX
        ELSE
            db NONE
        ENDC
    ENDR
ENDR

; CountBoxes: returns b = Red's boxes, c = Gold's.
CountBoxes:
    ld bc, 0
    ld hl, wDBox
    ld e, BOXES
.loop
    ld a, [hli]
    cp RED
    jr nz, .notRed
    inc b
.notRed
    cp GOLD
    jr nz, .notGold
    inc c
.notGold
    dec e
    jr nz, .loop
    ret

; ===========================================================================
; Kip: finish a box when it can, never hand one over when it doesn't have to

; ChooseKipLine: returns a = Kip's line. Each free line gets a score:
;   64, +80 for each box it finishes, -30 for each box it leaves with three
;   sides (a gift for the other side), and 0-7 of luck to break ties.
ChooseKipLine:
    xor a
    ld [wDBest], a
    ld [wDI], a
    call Random             ; start somewhere different each time
    and 63
    cp LINES
    jr c, .start
    sub LINES
.start
    ld [wDStart], a
    ld [wDBestLine], a
.try
    ld a, [wDStart]
    ld l, a
    ld h, HIGH(wDLine)
    ld a, [hl]
    and a
    jr nz, .next            ; already drawn
    ld a, l
    call LineBoxes
    ld b, 64
    ld a, d
    call ScoreBox
    ld a, e
    call ScoreBox
    call Random
    and 7
    add b
    ld hl, wDBest
    cp [hl]
    jr c, .next
    jr z, .next
    ld [hl], a
    ld a, [wDStart]
    ld [wDBestLine], a
.next
    ld a, [wDStart]         ; step on, wrapping round after line 59
    inc a
    cp LINES
    jr c, .noWrap
    xor a
.noWrap
    ld [wDStart], a
    ld hl, wDI
    inc [hl]
    ld a, [hl]
    cp LINES
    jr nz, .try
    ld a, [wDBestLine]
    ret

; ScoreBox: a = a box next to the line (or NONE), b = score so far. Keeps d, e.
ScoreBox:
    cp NONE
    ret z
    push bc
    call SidesDrawn
    pop bc
    cp 3
    jr nz, .notFinish
    ld a, b                 ; this line finishes it
    add 80
    ld b, a
    ret
.notFinish
    cp 2
    ret nz
    ld a, b                 ; this line would leave it one side short: a gift
    sub 30
    ld b, a
    ret

; ===========================================================================
; The cursor
;
; The cursor lives on a grid that runs 0-10 each way: even numbers are dots,
; odd numbers are the gaps between them. A spot where x is odd and y is even is
; an across line; x even and y odd is an up-and-down line. The cursor only ever
; sits on a line. Left/right jumps to the next line of the same kind; up/down
; swaps between an across line and the up-and-down line beside it, so every
; line is in reach.

MoveCursor:
    ldh a, [hDirs]
    and a
    ret z
    ld b, a
    ld hl, wDCurX
    bit PADB_RIGHT, b
    jr z, .notRight
    xor a
    ld [wDCurRight], a
    ld a, [hl]
    add 2
    cp GRID + 1
    jr nc, .notRight
    ld [hl], a
.notRight
    bit PADB_LEFT, b
    jr z, .notLeft
    xor a
    ld [wDCurRight], a
    ld a, [hl]
    sub 2
    jr c, .notLeft
    ld [hl], a
.notLeft
    bit PADB_DOWN, b
    jr z, .notDown
    ld a, [wDCurY]
    cp GRID
    jr z, .notDown
    inc a
    ld [wDCurY], a
    call SwapKind
.notDown
    bit PADB_UP, b
    ret z
    ld a, [wDCurY]
    and a
    ret z
    dec a
    ld [wDCurY], a
    ; fall through

; SwapKind: y just moved by one, so x must move by one too to land on a line.
SwapKind:
    ld hl, wDCurX
    ld a, [wDCurY]
    bit 0, a
    jr z, .toAcross
    ; now on an up-and-down row: from across line x (odd), go to x-1 or x+1
    ld a, [wDCurRight]
    and a
    jr nz, .right
    dec [hl]
    ret
.right
    inc [hl]
    ret
.toAcross
    ; now on an across row: from up-and-down line x (even), go to x+1, or x-1
    ; at the right edge (and remember to come back that way)
    ld a, [hl]
    cp GRID
    jr z, .edge
    inc [hl]
    xor a
    ld [wDCurRight], a
    ret
.edge
    dec [hl]
    ld a, 1
    ld [wDCurRight], a
    ret

; CursorLine: returns a = the line under the cursor.
CursorLine:
    ld a, [wDCurY]
    srl a
    ld b, a                 ; row
    ld a, [wDCurX]
    srl a
    ld c, a                 ; column
    ld a, [wDCurY]
    bit 0, a
    jr nz, .vertical
    ld a, b                 ; across: row * 5 + column
    add a
    add a
    add b
    add c
    ret
.vertical
    ld a, b                 ; up and down: 30 + row * 6 + column
    add a
    add b
    add a
    add c
    add VLINE0
    ret

; ShowLineCursor: corner sprites around the line under the cursor. An across
; line's two tiles are at pixel x = 12 * cx - 4 (cx odd), y = 12 * cy + 8;
; an up-and-down line's at x = 12 * cx, y = 12 * cy + 4. The box drawn round it
; is 4 pixels bigger on every side.
ShowLineCursor:
    ld a, [wDCurX]          ; 12 * cx
    ld b, a
    add a
    add b
    add a
    add a
    ld b, a
    ld a, [wDCurY]          ; 12 * cy
    ld c, a
    add a
    add c
    add a
    add a
    ld c, a
    ld a, [wDCurY]
    bit 0, a
    jr nz, .vertical
    ld a, b                 ; across: 24 x 16 box from (x - 4, y - 4)
    sub 8
    ld b, a
    ld a, c
    add 4
    ld c, a
    ld d, 16                ; right corner sprites this far right of the left ones
    ld e, 8                 ; bottom ones this far down
    jr Corners
.vertical
    ld a, b                 ; up and down: 16 x 24 box from (x - 4, y - 4)
    sub 4
    ld b, a
    ld d, 8
    ld e, 16
    ; fall through

; Corners: b = x, c = y of the top-left corner sprite; d, e = how far right and
; down the other corners go. Uses sprites 0-3, like ShowCursor.
Corners:
    push de
    push bc
    ld d, T_CURSOR
    ld e, 0
    xor a
    call SetSprite          ; top-left
    pop bc
    pop de
    push de
    push bc
    ld a, b
    add d
    ld b, a
    ld d, T_CURSOR
    ld e, 1
    ld a, OAMF_XFLIP
    call SetSprite          ; top-right
    pop bc
    pop de
    push de
    push bc
    ld a, c
    add e
    ld c, a
    ld d, T_CURSOR
    ld e, 2
    ld a, OAMF_YFLIP
    call SetSprite          ; bottom-left
    pop bc
    pop de
    ld a, b
    add d
    ld b, a
    ld a, c
    add e
    ld c, a
    ld d, T_CURSOR
    ld e, 3
    ld a, OAMF_XFLIP | OAMF_YFLIP
    call SetSprite          ; bottom-right
    ; fall through

; ShowBar: a bright bar over the line under the cursor, blinking, if that line
; is still free (sprites 4 and 5). An across line's tiles start at pixel
; x = 12 * cx - 4, y = 12 * cy + 8; an up-and-down line's at x = 12 * cx, y = 12 * cy + 4.
ShowBar:
    ld hl, wDBlink
    inc [hl]
    ld a, [hl]
    and 31
    cp 22                   ; on for 22 frames, off for 10
    jr nc, HideBar
    call CursorLine
    ld l, a
    ld h, HIGH(wDLine)
    ld a, [hl]
    and a
    jr nz, HideBar          ; already drawn: the corners are enough
    ld a, [wDCurX]          ; 12 * cx
    ld b, a
    add a
    add b
    add a
    add a
    ld b, a
    ld a, [wDCurY]          ; 12 * cy
    ld c, a
    add a
    add c
    add a
    add a
    ld c, a
    ld a, [wDCurY]
    bit 0, a
    jr nz, .vertical
    ld a, b                 ; across: two tiles side by side
    sub 4
    ld b, a
    ld a, c
    add 8
    ld c, a
    ld d, T_HSEL
    ld e, 4
    push bc
    xor a
    call SetSprite
    pop bc
    ld a, b
    add 8
    ld b, a
    jr .second
.vertical
    ld a, c                 ; up and down: one tile above the other
    add 4
    ld c, a
    ld d, T_VSEL
    ld e, 4
    push bc
    xor a
    call SetSprite
    pop bc
    ld a, c
    add 8
    ld c, a
.second
    ld e, 5
    xor a
    jp SetSprite

; HideBar: sprites 4 and 5 off screen.
HideBar:
    ld hl, wShadowOAM + 4 * 4
    ld bc, 2 * 4
    xor a
    jp FillBytes

; ===========================================================================
; Drawing

DotsDrawAll:
    call DrawField
    call DrawDots
    call DrawLines
    call DrawBoxes
    call CountBoxes
    call PDrawPanel
    jp PDrawStatus

; DrawField: the green playing field (16 x 16 tiles from row 1), written
; straight into the buffers a row at a time.
DrawField:
    ld c, 1
.row
    ld b, 0
    push bc
    call MapAddr
    push hl
    ld bc, 16
    xor a
    call FillBytes          ; blank tiles
    pop hl
    ld de, MAP_BYTES
    add hl, de
    ld bc, 16
    ld a, PAL_GOLD
    call FillBytes          ; in the field's green
    pop bc
    inc c
    ld a, c
    cp 17
    jr nz, .row
    jp MarkChanged

DrawDots:
    ld a, PAL_RED           ; gold dots (colour 3 of the red palette)
    ldh [hTextPal], a
    ld c, 1
.row
    ld b, 0
.dot
    push bc
    ld a, T_DOT
    call PutTile
    pop bc
    ld a, b
    add 3
    ld b, a
    cp 18
    jr nz, .dot
    ld a, c
    add 3
    ld c, a
    cp 19
    jr nz, .row
    ret

; DrawLines: every line, drawn or not. Drawn lines are solid in the colour of
; whoever drew them (the last one lit up); the rest are faint dashes.
DrawLines:
    xor a
    ld [wDI], a
.line
    ; colour and tile
    ld a, [wDI]
    ld l, a
    ld h, HIGH(wDLine)
    ld a, [hl]
    and a
    jr nz, .drawn
    ld a, PAL_GOLD
    ld d, T_HDASH
    jr .colour
.drawn
    ld d, T_HLINE
    cp RED
    ld a, PAL_RED
    jr z, .owner
    ld a, PAL_GOLD
.owner
    ld e, a
    ld a, [wDLast]
    cp l
    ld a, e
    jr nz, .colour
    add PAL_RED_HI - PAL_RED
.colour
    ldh [hTextPal], a
    ; where: across lines are 0-29, up-and-down 30-59 (their tiles are one on)
    ld a, l
    cp VLINE0
    jr nc, .vertical
    ld b, 0                 ; across: row = line / 5, column = line mod 5
.div5
    cp 5
    jr c, .gotRow5
    sub 5
    inc b
    jr .div5
.gotRow5
    ld c, a                 ; tile x = 3 * column + 1, y = 3 * row + 1
    add a
    add c
    inc a
    ld e, a
    ld a, b
    add a
    add b
    inc a
    ld c, a
    ld b, e
    call PutTwo             ; across: this tile and the one to its right
    jr .next
.vertical
    sub VLINE0
    ld b, 0                 ; row = n / 6, column = n mod 6
.div6
    cp 6
    jr c, .gotRow6
    sub 6
    inc b
    jr .div6
.gotRow6
    ld c, a                 ; tile x = 3 * column, y = 3 * row + 2
    add a
    add c
    ld e, a
    ld a, b
    add a
    add b
    add 2
    ld c, a
    ld b, e
    inc d                   ; the up-and-down tile follows the across one
    ld e, 1                 ; up and down: this tile and the one below it
    call PutTwoDown
.next
    ld hl, wDI
    inc [hl]
    ld a, [hl]
    cp LINES
    jp nz, .line
    ret

; PutTwo: b = x, c = y, d = tile. Puts it there and one to the right.
; PutTwoDown: the same, but the second goes one below.
PutTwo:
    ld e, 0
PutTwoDown:
    push de
    push bc
    ld a, d
    call PutTile            ; PutTile uses b, c, d and e, so keep them
    pop bc
    pop de
    ld a, e
    and a
    jr nz, .down
    inc b
    jr .second
.down
    inc c
.second
    ld a, d
    jp PutTile

; DrawBoxes: a disc in each claimed box, in its owner's colour.
DrawBoxes:
    xor a
    ld [wDI], a
.box
    ld a, [wDI]
    ld l, a
    ld h, HIGH(wDBox)
    ld a, [hl]
    and a
    jr z, .next
    cp RED
    ld a, PAL_RED
    jr z, .pal
    ld a, PAL_GOLD
.pal
    ldh [hTextPal], a
    ld a, l
    ld b, 0                 ; row = box / 5, column = box mod 5
.div5
    cp 5
    jr c, .got
    sub 5
    inc b
    jr .div5
.got
    ld c, a                 ; tile x = 3 * column + 1, y = 3 * row + 2
    add a
    add c
    inc a
    ld e, a
    ld a, b
    add a
    add b
    add 2
    ld c, a
    ld b, e
    ld a, T_MAN
    call Put2x2
.next
    ld hl, wDI
    inc [hl]
    ld a, [hl]
    cp BOXES
    jr nz, .box
    ret

TxtDotsTitle: db "DOTS & BOXES", STR_END
TxtTaken:     db "THAT LINE IS DRAWN", STR_END
