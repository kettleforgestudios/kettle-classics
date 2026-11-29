; Four in a row for Kip's Parlor (a classic public-domain game).
;
; Rules: the board stands up, 7 columns by 6 rows. Players take turns dropping a
; disc into a column; it falls to the lowest empty spot. Four of your discs in a
; line (across, up and down, or slanted) wins. A full board is a draw.
;
; The board is 42 bytes, one per spot, row by row from the top (spot = row * 7 +
; column): 0 = empty, RED or GOLD. Red moves first. In link play each move is
; one MOVE message: A = the column (0-6), B = 0.

INCLUDE "hardware.inc"
INCLUDE "tiles.inc"
INCLUDE "game.inc"
INCLUDE "link.inc"
INCLUDE "parlor.inc"

DEF COLS     EQU 7
DEF ROWS     EQU 6
DEF SPOTS    EQU COLS * ROWS
DEF NONE     EQU $FF
DEF BOARD_X  EQU 1          ; screen column of the board's left edge
DEF BOARD_Y  EQU 3          ; screen row of the board's top (the disc to drop sits above it)

SECTION "Four board", WRAMX, ALIGN[8]
wFBoard:   ds SPOTS         ; the board
SECTION "Four marks", WRAMX, ALIGN[8]
wFWin:     ds SPOTS         ; 1 = part of the winning line (shown lit up)

SECTION "Four vars", WRAMX
wFCol:     db               ; the column the player's disc hangs over
wFMove:    db               ; the column being played
wFRow:     db               ; the row it landed in
wFLast:    db               ; the spot of the last disc (lit up), or NONE
wFCount:   db               ; discs on the board
; RunAt working space
wFSide:    db
wFR0:      db
wFC0:      db
wFDir:     db
wFDr:      db
wFDc:      db
wFRun:     db
wFTotal:   db
wFBestRun: db
wFMarking: db               ; 1 = RunAt also marks a line of four in wFWin
wFMarkNow: db
; Kip's working space
wFTryCol:  db
wFTryRow:  db
wFScore:   db
wFBest:    db
wFBestCol: db
wFSq:      db

SECTION "Four", ROMX

; ===========================================================================
; Starting a game

FourEnter::
    call HideSprites
    ld hl, wFBoard
    ld bc, SPOTS
    xor a
    call FillBytes
    ld hl, wFWin
    ld bc, SPOTS
    xor a
    call FillBytes
    xor a
    ld [wFCount], a
    ld [wFMarking], a
    ld [wFMarkNow], a
    ld a, NONE
    ld [wFLast], a
    ld a, 3                 ; start over the middle column
    ld [wFCol], a
    ld a, RED
    ld [wPTurn], a
    ld a, STATE_FOUR
    ld [wPState], a
    ld a, LOW(FourDrawAll)
    ld [wPDrawAll], a
    ld a, HIGH(FourDrawAll)
    ld [wPDrawAll + 1], a
    call ClearScreen
    ld de, TxtFourTitle
    call PDrawFrame
    ; fall through

BeginTurn:
    call PStartTurn
    jp FourDrawAll

; ===========================================================================
; Every frame

FourUpdate::
    ld a, [wPPhase]
    ld hl, PhaseTable
    jp CallFromTable
PhaseTable:
    dw HumanTurn, KipTurn, RemoteTurn, POverUpdate, PPauseUpdate

; --- a player on this device: left/right picks the column, A drops ---
HumanTurn:
    call PCheckQuit
    ret c
    ldh a, [hPressed]
    bit PADB_START, a
    jp nz, POpenPause
    ldh a, [hDirs]
    ld b, a
    ld hl, wFCol
    ld a, [hl]
    bit PADB_LEFT, b
    jr z, .notLeft
    and a
    jr z, .notLeft
    dec a
.notLeft
    bit PADB_RIGHT, b
    jr z, .notRight
    cp COLS - 1
    jr z, .notRight
    inc a
.notRight
    cp [hl]
    jr z, .still
    ld [hl], a
    call DrawDropper
.still
    ldh a, [hPressed]
    bit PADB_A, a
    ret z
    ld a, [wFCol]
    call ColumnRow
    cp NONE
    jr nz, .drop
    ld a, SFX_BAD           ; that column is full
    call PlaySfx
    ld hl, TxtFull
    call PSetStatus
    jp PDrawStatus
.drop
    ld a, [wFCol]
    jp DropDisc

; --- Kip's turn ---
KipTurn:
    call PKipReady
    ret nz
    call ChooseKipColumn
    jp DropDisc

; --- the link partner's turn ---
RemoteTurn:
    call PRemoteWait
    ret nc
    ld a, b                 ; never trust a move without checking it
    cp COLS
    jp nc, PLinkError
    ld [wFMove], a
    call ColumnRow
    cp NONE
    jp z, PLinkError
    ld a, [wFMove]
    jp DropDisc

; ===========================================================================
; Making a move (the same for a player, Kip, or the link partner)

; DropDisc: a = column (it has room). Drops the disc, then checks for a win.
DropDisc:
    ld [wFMove], a
    ld b, a                 ; tell the link partner, if this side is ours
    ld c, 0
    call PSendMove
    ld a, [wFMove]
    call ColumnRow
    ld [wFRow], a
    ld b, a
    ld a, [wFMove]
    ld c, a
    call Spot
    ld [wFLast], a
    ld l, a
    ld h, HIGH(wFBoard)
    ld a, [wPTurn]
    ld [hl], a
    ld hl, wFCount
    inc [hl]
    ld a, SFX_MOVE
    call PlaySfx
    ; four in a line? (this pass also lights up the winning discs)
    ld a, 1
    ld [wFMarking], a
    ld a, [wFRow]
    ld b, a
    ld a, [wFMove]
    ld c, a
    ld a, [wPTurn]
    call RunAt
    push af
    xor a
    ld [wFMarking], a
    pop af
    cp 4
    jr c, .noWin
    ld a, [wPTurn]
    jp PGameOver
.noWin
    ld a, [wFCount]
    cp SPOTS
    jr nz, .next
    xor a                   ; the board is full: a draw
    jp PGameOver
.next
    call PSwapTurn
    jp BeginTurn

; ===========================================================================
; Rules

; Spot: b = row, c = column. Returns a = row * 7 + column.
Spot:
    ld a, b
    add a
    add a
    add a
    sub b
    add c
    ret

; ColumnRow: a = column. Returns a = the lowest empty row in it, or NONE if full.
ColumnRow:
    ld c, a
    ld b, ROWS - 1
.loop
    call Spot
    ld l, a
    ld h, HIGH(wFBoard)
    ld a, [hl]
    and a
    jr z, .found
    dec b
    ld a, b
    cp NONE
    jr nz, .loop
    ret
.found
    ld a, b
    ret

; RunAt: b = row, c = column, a = side. Returns a = the longest line of that
; side's discs through this spot, counting the spot itself (whatever is in it).
; With wFMarking = 1, any line of four or more is also marked in wFWin.
RunAt:
    ld [wFSide], a
    ld a, b
    ld [wFR0], a
    ld a, c
    ld [wFC0], a
    xor a
    ld [wFBestRun], a
    ld [wFDir], a
.dir
    ld a, [wFDir]           ; one of the four line directions
    add a
    ld hl, DirTable
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ld a, [hli]
    ld [wFDr], a
    ld a, [hl]
    ld [wFDc], a
    call Walk               ; count one way...
    ld [wFRun], a
    call Reverse
    call Walk               ; ...and the other way
    ld hl, wFRun
    add [hl]
    inc a                   ; plus the spot itself
    ld [wFTotal], a
    ld a, [wFMarking]
    and a
    jr z, .keep
    ld a, [wFTotal]
    cp 4
    jr c, .keep
    ld a, 1                 ; a winning line: walk it again, marking each disc
    ld [wFMarkNow], a
    call Walk
    call Reverse
    call Walk
    xor a
    ld [wFMarkNow], a
    ld a, [wFR0]
    ld b, a
    ld a, [wFC0]
    ld c, a
    call Spot
    ld l, a
    ld h, HIGH(wFWin)
    ld [hl], 1
.keep
    ld a, [wFTotal]
    ld hl, wFBestRun
    cp [hl]
    jr c, .next
    ld [hl], a
.next
    ld hl, wFDir
    inc [hl]
    ld a, [hl]
    cp 4
    jr nz, .dir
    ld a, [wFBestRun]
    ret

; Reverse: turn the walking direction around.
Reverse:
    ld a, [wFDr]
    cpl
    inc a
    ld [wFDr], a
    ld a, [wFDc]
    cpl
    inc a
    ld [wFDc], a
    ret

; Walk: from the spot (wFR0, wFC0), step by (wFDr, wFDc) while the spot holds
; wFSide's disc. Returns a = how many. With wFMarkNow = 1, marks them in wFWin.
Walk:
    ld a, [wFR0]
    ld b, a
    ld a, [wFC0]
    ld c, a
    ld e, 0
.loop
    ld a, [wFDr]
    add b
    ld b, a
    cp ROWS                 ; off the board? (-1 wraps round to 255)
    jr nc, .done
    ld a, [wFDc]
    add c
    ld c, a
    cp COLS
    jr nc, .done
    call Spot
    ld l, a
    ld h, HIGH(wFBoard)
    ld a, [wFSide]
    cp [hl]
    jr nz, .done
    ld a, [wFMarkNow]
    and a
    jr z, .counted
    ld h, HIGH(wFWin)
    ld [hl], 1
.counted
    inc e
    jr .loop
.done
    ld a, e
    ret

; The four directions of a line, as (row step, column step).
DirTable:
    db 0, 1                 ; across
    db 1, 0                 ; up and down
    db 1, 1                 ; slanted down-right
    db 1, -1                ; slanted down-left

; ===========================================================================
; Kip: win if he can, block if he must, never hand over a win, prefer the middle

; ChooseKipColumn: returns a = Kip's column.
ChooseKipColumn:
    xor a
    ld [wFBest], a
    ld [wFTryCol], a
    ld a, 3
    ld [wFBestCol], a
.col
    ld a, [wFTryCol]
    call ColumnRow
    cp NONE
    jp z, .next
    ld [wFTryRow], a
    ; the middle columns make more lines: + (3 - distance from the middle) x 4
    ld a, [wFTryCol]
    sub 3
    jr nc, .dist
    cpl
    inc a
.dist
    ld b, a
    ld a, 3
    sub b
    add a
    add a
    add 60
    ld [wFScore], a
    ; a line for Kip
    ld a, [wFTryRow]
    ld b, a
    ld a, [wFTryCol]
    ld c, a
    ld a, [wPTurn]
    call RunAt
    cp 4
    jr c, .noWin
    ld a, 250               ; this wins: nothing beats it
    jr .have
.noWin
    ld b, a                 ; + 6 per disc in his longest line here
    add a
    add b
    add a
    ld hl, wFScore
    add [hl]
    ld [hl], a
    ; would the other side win here? Then block it.
    ld a, [wFTryRow]
    ld b, a
    ld a, [wFTryCol]
    ld c, a
    ld a, [wPTurn]
    xor RED ^ GOLD
    call RunAt
    cp 4
    jr c, .noBlock
    ld a, 200
    jr .have
.noBlock
    ; would it open the spot above for the other side to win? Avoid that.
    ld a, [wFTryRow]
    and a
    jr z, .safe
    dec a
    ld b, a
    ld a, [wFTryCol]
    ld c, a
    ld a, [wPTurn]
    xor RED ^ GOLD
    call RunAt
    cp 4
    jr c, .safe
    ld a, [wFScore]
    sub 50
    ld [wFScore], a
.safe
    call Random             ; a little surprise, so no two games are the same
    and 7
    ld hl, wFScore
    add [hl]
.have
    ld hl, wFBest
    cp [hl]
    jr c, .next
    jr z, .next
    ld [hl], a
    ld a, [wFTryCol]
    ld [wFBestCol], a
.next
    ld hl, wFTryCol
    inc [hl]
    ld a, [hl]
    cp COLS
    jp nz, .col
    ld a, [wFBestCol]
    ret

; ===========================================================================
; Drawing

FourDrawAll:
    call DrawBoard
    call DrawDropper
    call CountDiscs
    call PDrawPanel
    jp PDrawStatus

; DrawBoard: every spot: an empty hole or a disc. The last disc and a winning
; line are lit up.
DrawBoard:
    xor a
    ld [wFSq], a
.spot
    ld a, [wFSq]
    ld l, a
    ld h, HIGH(wFBoard)
    ld d, [hl]              ; what's in it
    ld h, HIGH(wFWin)
    ld e, [hl]              ; lit up?
    ld hl, wFLast
    cp [hl]
    jr nz, .notLast
    ld e, 1
.notLast
    ld a, d
    and a
    jr nz, .disc
    ld a, PAL_GOLD          ; an empty hole with a wooden rim
    ldh [hTextPal], a
    ld a, T_HOLE
    jr .put
.disc
    cp RED
    ld a, PAL_RED
    jr z, .owner
    ld a, PAL_GOLD
.owner
    bit 0, e
    jr z, .unlit
    add PAL_RED_HI - PAL_RED
.unlit
    ldh [hTextPal], a
    ld a, T_MAN
.put
    push af
    ; screen position: x = 1 + column * 2, y = 3 + row * 2
    ld a, [wFSq]
    ld b, 0
.row
    sub COLS
    jr c, .gotRow
    inc b
    jr .row
.gotRow
    add COLS                ; a = column, b = row
    add a
    add BOARD_X
    ld d, a
    ld a, b
    add a
    add BOARD_Y
    ld c, a
    ld b, d
    pop af
    call Put2x2
    ld hl, wFSq
    inc [hl]
    ld a, [hl]
    cp SPOTS
    jr nz, .spot
    ret

; DrawDropper: the disc waiting above the board, over the picked column (only
; while a player on this device is choosing).
DrawDropper:
    ld a, PAL_TEXT
    ldh [hTextPal], a
    ld c, 1
.clearRow
    ld b, 0
.clear
    push bc
    xor a
    call PutTile
    pop bc
    inc b
    ld a, b
    cp 16
    jr nz, .clear
    inc c
    ld a, c
    cp BOARD_Y
    jr nz, .clearRow
    ld a, [wPPhase]
    cp PH_HUMAN
    ret nz
    ld a, [wPTurn]
    cp RED
    ld a, PAL_RED
    jr z, .pal
    ld a, PAL_GOLD
.pal
    ldh [hTextPal], a
    ld a, [wFCol]
    add a
    add BOARD_X
    ld b, a
    ld c, 1
    ld a, T_MAN
    jp Put2x2

; CountDiscs: returns b = Red's discs, c = Gold's.
CountDiscs:
    ld bc, 0
    ld hl, wFBoard
    ld e, SPOTS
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

TxtFourTitle:   db "FOUR IN A ROW", STR_END
TxtFull:        db "THAT COLUMN IS FULL", STR_END
