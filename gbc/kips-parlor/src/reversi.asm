; Reversi for Kip's Parlor (the classic public-domain disc-flipping game).
;
; Rules: 8x8 board, two discs each in the middle to start. On your turn, place a
; disc so that one or more lines of the other side's discs (across, up and down
; or slanted) are trapped between it and another of your discs. All trapped
; discs flip to your colour. If you can't trap anything you pass. When neither
; side can move, whoever has more discs wins.
;
; The board is 64 bytes, row by row from the top-left (square = row * 8 +
; column): 0 = empty, RED or GOLD. Red moves first. In link play each move is
; one MOVE message: A = the square (0-63), B = 0. Passing sends nothing: both
; consoles see that there is no move and pass by themselves.

INCLUDE "hardware.inc"
INCLUDE "tiles.inc"
INCLUDE "game.inc"
INCLUDE "link.inc"
INCLUDE "parlor.inc"

DEF NONE       EQU $FF
DEF PASS_DELAY EQU 60       ; frames "no move, pass" stays up
DEF LAB_PASS   EQU 8

SECTION "Reversi board", WRAMX, ALIGN[8]
wRBoard:   ds 64
SECTION "Reversi marks", WRAMX, ALIGN[8]
wRMark:    ds 64            ; 1 = a legal square for the side to move
SECTION "Reversi moves", WRAMX
wRMoves:   ds 64            ; the legal squares, as a list
wRCount:   db               ; how many
wRSide:    db               ; whose moves GenMoves / Flips look at
wRApply:   db               ; 1 = Flips turns the discs over, 0 = only counts
wRSq:      db
wRDir:     db
wRDr:      db
wRDc:      db
wRRun:     db
wRTotal:   db
wRLast:    db               ; the last square played (lit up), or NONE
wRCurRow:  db               ; cursor
wRCurCol:  db
wRBest:    db
wRBestSq:  db
wRTry:     db
wRGSq:     db

SECTION "Reversi", ROMX

; ===========================================================================
; Starting a game

ReversiEnter::
    call HideSprites
    ld hl, wRBoard
    ld bc, 64
    xor a
    call FillBytes
    ld a, GOLD              ; the four middle discs
    ld [wRBoard + 27], a
    ld [wRBoard + 36], a
    ld a, RED
    ld [wRBoard + 28], a
    ld [wRBoard + 35], a
    xor a
    ld [wRApply], a
    ld a, NONE
    ld [wRLast], a
    ld a, 2                 ; cursor starts on one of Red's first moves
    ld [wRCurRow], a
    ld a, 3
    ld [wRCurCol], a
    ld a, RED
    ld [wPTurn], a
    ld a, STATE_REVERSI
    ld [wPState], a
    ld a, LOW(ReversiDrawAll)
    ld [wPDrawAll], a
    ld a, HIGH(ReversiDrawAll)
    ld [wPDrawAll + 1], a
    call ClearScreen
    ld de, TxtReversiTitle
    call PDrawFrame
    ; fall through

; BeginTurn: list the moves of whoever's turn it is. No move: pass, or end the
; game if the other side can't move either.
BeginTurn:
    ld a, [wPTurn]
    ld [wRSide], a
    call GenMoves
    ld a, [wRCount]
    and a
    jr nz, .canMove
    ld a, [wPTurn]
    xor RED ^ GOLD
    ld [wRSide], a
    call GenMoves
    ld a, [wRCount]
    and a
    jp z, EndGame
    ; pass: say so for a moment, then it's the other side's turn
    xor a
    ld [wRCount], a
    call PassText
    call PSetStatus
    ld a, PH_WAIT
    ld [wPPhase], a
    ld a, [wMode]
    cp MODE_LAB
    ld a, PASS_DELAY
    jr nz, .delay
    ld a, LAB_PASS
.delay
    ld [wPTimer], a
    jp ReversiDrawAll
.canMove
    call PStartTurn
    jp ReversiDrawAll

; PassText: returns hl = "no move" text for the side whose turn it is.
PassText:
    ld a, [wMode]
    cp MODE_2P
    jr z, .colour
    cp MODE_LAB
    jr z, .colour
    ld a, [wPTurn]
    call PController
    ld hl, TxtYouPass
    cp CTRL_HUMAN
    ret z
    ld hl, TxtKipPass
    cp CTRL_KIP
    ret z
    ld hl, TxtPartnerPass
    ret
.colour
    ld hl, TxtRedPass
    ld a, [wPTurn]
    cp RED
    ret z
    ld hl, TxtGoldPass
    ret

; EndGame: nobody can move. More discs wins.
EndGame:
    call CountDiscs
    ld a, b
    cp c
    ld a, 0
    jr z, .over
    ld a, RED
    jr nc, .over
    ld a, GOLD
.over
    jp PGameOver

; ===========================================================================
; Every frame

ReversiUpdate::
    ld a, [wPPhase]
    ld hl, PhaseTable
    jp CallFromTable
PhaseTable:
    dw HumanTurn, KipTurn, RemoteTurn, POverUpdate, PPauseUpdate, PassWait

; --- a player on this device: move the cursor, A places a disc ---
HumanTurn:
    call PCheckQuit
    ret c
    ldh a, [hPressed]
    bit PADB_START, a
    jp nz, POpenPause
    call MoveCursor
    ldh a, [hPressed]
    bit PADB_A, a
    jp z, ShowBoardCursor
    ld a, [wRCurRow]
    add a
    add a
    add a
    ld b, a
    ld a, [wRCurCol]
    add b
    ld l, a
    ld h, HIGH(wRMark)
    bit 0, [hl]
    jr z, .refuse
    ld a, l
    push af                 ; HideCursor uses hl, so keep the square safe
    call HideCursor
    pop af
    jp PlaceDisc
.refuse
    ld a, SFX_BAD
    call PlaySfx
    ld hl, TxtCantPlace
    call PSetStatus
    call PDrawStatus
    jp ShowBoardCursor

; --- Kip's turn ---
KipTurn:
    call PKipReady
    ret nz
    call ChooseKipSquare
    jp PlaceDisc

; --- the link partner's turn ---
RemoteTurn:
    call PRemoteWait
    ret nc
    ld a, b                 ; never trust a move without checking it
    cp 64
    jp nc, PLinkError
    ld l, a
    ld h, HIGH(wRMark)
    bit 0, [hl]
    jp z, PLinkError
    jp PlaceDisc

; --- "no move, pass" is showing ---
PassWait:
    call HideCursor
    ld hl, wPTimer
    dec [hl]
    ret nz
    call PSwapTurn
    jp BeginTurn

; ===========================================================================
; Making a move (the same for a player, Kip, or the link partner)

; PlaceDisc: a = a legal square. Places the disc and flips what it traps.
PlaceDisc:
    ld [wRLast], a
    ld b, a                 ; tell the link partner, if this side is ours
    ld c, 0
    call PSendMove
    ld a, [wPTurn]
    ld [wRSide], a
    ld a, 1
    ld [wRApply], a
    ld a, [wRLast]
    call Flips
    xor a
    ld [wRApply], a
    ld a, [wRLast]
    ld l, a
    ld h, HIGH(wRBoard)
    ld a, [wPTurn]
    ld [hl], a
    ld a, SFX_CAPTURE
    call PlaySfx
    call PSwapTurn
    jp BeginTurn

; ===========================================================================
; Rules

; GenMoves: list every legal square for side wRSide in wRMoves (and wRMark).
GenMoves:
    ld hl, wRMark
    ld bc, 64
    xor a
    call FillBytes
    xor a
    ld [wRCount], a
    ld [wRGSq], a
.square
    ld a, [wRGSq]
    ld l, a
    ld h, HIGH(wRBoard)
    ld a, [hl]
    and a
    jr nz, .next            ; taken
    ld a, l
    call Flips
    and a
    jr z, .next             ; traps nothing
    ld a, [wRGSq]
    ld l, a
    ld h, HIGH(wRMark)
    ld [hl], 1
    ld hl, wRCount
    ld a, [hl]
    inc [hl]
    ld hl, wRMoves
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ld a, [wRGSq]
    ld [hl], a
.next
    ld hl, wRGSq
    inc [hl]
    ld a, [hl]
    cp 64
    jr nz, .square
    ret

; Flips: a = an empty square. Returns a = how many discs a disc of side wRSide
; there would trap, in all 8 directions. With wRApply = 1 it flips them too.
Flips:
    ld [wRSq], a
    xor a
    ld [wRTotal], a
    ld [wRDir], a
.dir
    ld a, [wRDir]
    add a
    ld hl, DirTable
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ld a, [hli]
    ld [wRDr], a
    ld a, [hl]
    ld [wRDc], a
    call Ray
    and a
    jr z, .next
    ld [wRRun], a
    ld hl, wRTotal
    add [hl]
    ld [hl], a
    ld a, [wRApply]
    and a
    jr z, .next
    ld a, [wRRun]
    call TurnRay
.next
    ld hl, wRDir
    inc [hl]
    ld a, [hl]
    cp 8
    jr nz, .dir
    ld a, [wRTotal]
    ret

; RayStart: returns b = row, c = column of wRSq.
RayStart:
    ld a, [wRSq]
    and 7
    ld c, a
    ld a, [wRSq]
    rrca
    rrca
    rrca
    and 7
    ld b, a
    ret

; RayStep: move (b, c) one step in direction (wRDr, wRDc). Returns carry set and
; hl = the square on the board, or carry clear if it fell off the edge.
RayStep:
    ld a, [wRDr]
    add b
    ld b, a
    cp 8                    ; -1 wraps round to 255
    ret nc
    ld a, [wRDc]
    add c
    ld c, a
    cp 8
    ret nc
    ld a, b
    add a
    add a
    add a
    add c
    ld l, a
    ld h, HIGH(wRBoard)
    scf
    ret

; Ray: count the other side's discs from wRSq in one direction. Returns a = that
; count if one of wRSide's discs closes the line, or 0 if it doesn't.
Ray:
    call RayStart
    ld e, 0
.loop
    call RayStep
    jr nc, .open
    ld a, [hl]
    and a
    jr z, .open             ; an empty square: nothing trapped
    ld d, a
    ld a, [wRSide]
    cp d
    jr z, .closed
    inc e
    jr .loop
.closed
    ld a, e
    ret
.open
    xor a
    ret

; TurnRay: a = count. Flips that many discs from wRSq in the current direction.
TurnRay:
    ld e, a
    call RayStart
.loop
    call RayStep
    ld a, [wRSide]
    ld [hl], a
    dec e
    jr nz, .loop
    ret

; The eight directions, as (row step, column step).
DirTable:
    db -1, 0,  1, 0,  0, -1,  0, 1
    db -1, -1, -1, 1,  1, -1,  1, 1

; ===========================================================================
; Kip: corners are gold, the squares next to them are traps, flips help a bit

; ChooseKipSquare: returns a = Kip's square (from wRMoves).
ChooseKipSquare:
    xor a
    ld [wRBest], a
    ld [wRTry], a
    ld a, [wRMoves]
    ld [wRBestSq], a
.try
    ld a, [wRTry]
    ld hl, wRMoves
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ld a, [hl]
    ld [wRSq], a
    ; score = 100 + the square's worth + 2 x discs flipped + a little luck
    ld hl, Worth
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ld a, [hl]
    add 100
    ld d, a
    push de
    ld a, [wPTurn]
    ld [wRSide], a
    ld a, [wRSq]
    call Flips
    pop de
    add a
    add d
    ld d, a
    call Random
    and 7
    add d
    ld hl, wRBest
    cp [hl]
    jr c, .next
    jr z, .next
    ld [hl], a
    ld a, [wRSq]
    ld [wRBestSq], a
.next
    ld hl, wRTry
    inc [hl]
    ld a, [wRCount]
    cp [hl]
    jr nz, .try
    ld a, [wRBestSq]
    ret

; How much Kip likes each square (corners best, next to a corner worst).
Worth:
    db  60, -25,  10,   5,   5,  10, -25,  60
    db -25, -30,  -2,  -2,  -2,  -2, -30, -25
    db  10,  -2,   3,   1,   1,   3,  -2,  10
    db   5,  -2,   1,   0,   0,   1,  -2,   5
    db   5,  -2,   1,   0,   0,   1,  -2,   5
    db  10,  -2,   3,   1,   1,   3,  -2,  10
    db -25, -30,  -2,  -2,  -2,  -2, -30, -25
    db  60, -25,  10,   5,   5,  10, -25,  60

; ===========================================================================
; Cursor and drawing

; MoveCursor: the D-pad moves the cursor (it stops at the edges).
MoveCursor:
    ldh a, [hDirs]
    and a
    ret z
    ld b, a
    ld hl, wRCurCol
    bit PADB_RIGHT, b
    jr z, .notRight
    ld a, [hl]
    cp 7
    jr z, .notRight
    inc [hl]
.notRight
    bit PADB_LEFT, b
    jr z, .notLeft
    ld a, [hl]
    and a
    jr z, .notLeft
    dec [hl]
.notLeft
    ld hl, wRCurRow
    bit PADB_DOWN, b
    jr z, .notDown
    ld a, [hl]
    cp 7
    jr z, .notDown
    inc [hl]
.notDown
    bit PADB_UP, b
    jr z, .notUp
    ld a, [hl]
    and a
    jr z, .notUp
    dec [hl]
.notUp
    ret

; ShowBoardCursor: corner sprites around the cursor's square.
ShowBoardCursor:
    ld a, [wRCurCol]
    swap a                  ; * 16 pixels
    ld b, a
    ld a, [wRCurRow]
    swap a
    add 8                   ; the board starts one tile down
    ld c, a
    jp ShowCursor

ReversiDrawAll:
    call DrawBoard
    call CountDiscs
    call PDrawPanel
    jp PDrawStatus

; DrawBoard: all 64 squares. Where the player on this device may go lights up,
; and so does the last disc played.
DrawBoard:
    xor a
    ld [wRGSq], a
.square
    ld a, [wRGSq]
    ld l, a
    ld h, HIGH(wRBoard)
    ld d, [hl]              ; what's on it
    ld e, 0                 ; lit up?
    ld a, [wPPhase]
    cp PH_HUMAN
    jr nz, .noMark
    ld h, HIGH(wRMark)
    ld e, [hl]
.noMark
    ld a, [wRLast]
    cp l
    jr nz, .notLast
    ld e, 1
.notLast
    ld a, d
    and a
    jr nz, .disc
    ld a, PAL_GOLD
    ld b, T_CELL
    jr .light
.disc
    ld b, T_DISC
    cp RED
    ld a, PAL_RED
    jr z, .light
    ld a, PAL_GOLD
.light
    bit 0, e
    jr z, .put
    add PAL_RED_HI - PAL_RED
.put
    ldh [hTextPal], a
    ld a, [wRGSq]           ; screen position: column * 2, 1 + row * 2
    and 7
    add a
    ld d, a
    ld a, [wRGSq]
    and $38
    rrca
    rrca
    inc a
    ld c, a
    ld a, b
    ld b, d
    call Put2x2
    ld hl, wRGSq
    inc [hl]
    ld a, [hl]
    cp 64
    jr nz, .square
    ret

; CountDiscs: returns b = Red's discs, c = Gold's.
CountDiscs:
    ld bc, 0
    ld hl, wRBoard
    ld e, 64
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

TxtReversiTitle: db "REVERSI", STR_END
TxtCantPlace:    db "CAN'T GO THERE", STR_END
TxtYouPass:      db "NO MOVE: YOU PASS", STR_END
TxtKipPass:      db "NO MOVE: KIP PASSES", STR_END
TxtPartnerPass:  db "PARTNER PASSES", STR_END
TxtRedPass:      db "NO MOVE: RED PASSES", STR_END
TxtGoldPass:     db "GOLD PASSES", STR_END
