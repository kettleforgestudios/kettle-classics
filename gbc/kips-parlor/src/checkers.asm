; Checkers for Kip's Parlor (the classic public-domain game, 8x8 board).
;
; Rules: pieces move one square diagonally forward onto dark squares. Jumping an
; enemy piece removes it, and jumping is a must: if you can jump, you have to.
; After a jump, the same piece keeps jumping while it can. A piece reaching the
; far row becomes a king (moves both ways); being crowned ends the turn.
; You win when the other side has no pieces or no legal move left.
; 50 moves each with no jump is a draw.
;
; The board is 64 bytes, one per square, row by row from the top-left of Red's
; view (square = row * 8 + column). Each byte: 0 = empty, bits 0-1 = owner
; (1 Red, 2 Gold), bit 2 = king. Red starts at the bottom and moves first.
;
; A turn is made of "hops": a plain step, or one jump. Each hop is one link
; message, so a multi-jump is a few messages (see shared/link/LINK.md).

INCLUDE "hardware.inc"
INCLUDE "tiles.inc"
INCLUDE "game.inc"
INCLUDE "link.inc"

DEF RED   EQU 1
DEF GOLD  EQU 2
DEF KING  EQU %100

; who moves a side
DEF CTRL_HUMAN  EQU 0
DEF CTRL_KIP    EQU 1
DEF CTRL_REMOTE EQU 2

; what's happening (wPhase)
DEF PH_HUMAN  EQU 0   ; waiting for a player on this device
DEF PH_KIP    EQU 1   ; Kip is thinking
DEF PH_REMOTE EQU 2   ; waiting for the link partner's move
DEF PH_OVER   EQU 3   ; game over
DEF PH_PAUSE  EQU 4   ; pause menu

DEF KIP_DELAY  EQU 40 ; frames Kip "thinks" before a move, so you can follow it
DEF LAB_DELAY  EQU 2  ; ...and in the Lab, where speed matters more
DEF LAB_REST   EQU 90 ; frames the Lab shows a result before the next game
DEF DRAW_LIMIT EQU 100 ; turns in a row with no jump before it's a draw
DEF NO_SQUARE  EQU $FF

SECTION "Checkers board", WRAM0, ALIGN[8]
wBoard:     ds 64     ; the real board
SECTION "Checkers saved board", WRAM0, ALIGN[8]
wBoardSave: ds 64     ; a copy, so Kip can try a move and undo it
SECTION "Checkers moves", WRAM0, ALIGN[8]
wMoves:     ds 48 * 2 ; legal hops: (from, to) pairs. 12 pieces x 4 ways at most.
SECTION "Checkers marks", WRAM0, ALIGN[8]
wMark:      ds 64     ; per square, for drawing: bit 0 = can move, bit 1 = target

SECTION "Checkers vars", WRAM0
wMoveCount:  db       ; how many hops are in wMoves
wMoveJumps:  db       ; 1 = the hops in wMoves are jumps
wTurn:       db       ; RED or GOLD
wForced:     db       ; piece that must keep jumping, or NO_SQUARE
wSelected:   db       ; picked piece, or NO_SQUARE
wCurRow:     db       ; cursor position on screen (0-7, top to bottom)
wCurCol:     db
wPhase:      db
wKipTimer:   db
wQuiet:      db       ; turns since the last jump
wFlip:       db       ; 1 = Gold plays on this device: show the board upside down
wHints:      db       ; 1 = light up every piece that can move (Select)
wWinner:     db       ; RED, GOLD, or 0 for a draw
wPausePick:  db
wStatus:     dw       ; text on the bottom line
; hop being made
wHopFrom:    db
wHopTo:      db
wHopJumped:  db       ; 1 = it was a jump
wHopCrowned: db       ; 1 = the piece became a king
; GenHops working space
wGenSide:    db       ; whose hops to list
wGenOnly:    db       ; only this piece (or NO_SQUARE for all)
wGenJumps:   db       ; 1 = this pass looks for jumps
wGSq:        db
wGPiece:     db
wGDir:       db
wGDirEnd:    db
wGTmp:       db
; IsAttacked / Kip working space
wAtSq:       db
wAtEnemy:    db
wAtDir:      db
wBest:       db
wBestIdx:    db
wTryIdx:     db
wScore:      db
wLabGames::  db       ; Lab: games finished (tests check it goes up)

SECTION "Checkers", ROM0

; ===========================================================================
; Starting a game

CheckersEnter::
    call HideSprites
    ; set out the pieces: Gold on dark squares of rows 0-2, Red on rows 5-7
    ld hl, wBoard
    ld c, 0                 ; square number
.square
    xor a
    ld b, a                 ; assume empty
    ld a, c
    call IsDark
    jr nc, .put
    ld a, c
    cp 24
    jr nc, .notGold
    ld b, GOLD
    jr .put
.notGold
    cp 40
    jr c, .put
    ld b, RED
.put
    ld [hl], b
    inc hl
    inc c
    ld a, c
    cp 64
    jr nz, .square

    xor a
    ld [wQuiet], a
    ld [wHints], a
    ld [wWinner], a
    ; Gold's player sees the board upside down, so their pieces are at the bottom
    ld a, [wMode]
    cp MODE_JOIN
    ld a, 0
    jr nz, .flip
    inc a
.flip
    ld [wFlip], a
    ld a, 5                 ; cursor starts on the front row
    ld [wCurRow], a
    xor a
    ld [wCurCol], a
    ld a, RED
    ld [wTurn], a

    call ClearScreen
    call DrawFrame
    jp BeginTurn

; BeginTurn: list the hops for whoever's turn it is, and decide who moves.
BeginTurn:
    ld a, NO_SQUARE
    ld [wForced], a
    ld [wSelected], a
    ld [wGenOnly], a
    ld a, [wTurn]
    ld [wGenSide], a
    call GenHops
    ld a, [wMoveCount]
    and a
    jr nz, .canMove
    ld a, [wTurn]           ; stuck: the other side wins
    xor RED ^ GOLD
    jp GameOver
.canMove
    call SetPhaseForTurn
    jp DrawAll

; SetPhaseForTurn: pick PH_HUMAN / PH_KIP / PH_REMOTE and the status line.
SetPhaseForTurn:
    ld a, [wTurn]
    call Controller
    cp CTRL_KIP
    jr nz, .notKip
    ld a, PH_KIP
    ld [wPhase], a
    ld a, [wMode]
    cp MODE_LAB
    ld a, KIP_DELAY
    jr nz, .delay
    ld a, LAB_DELAY
.delay
    ld [wKipTimer], a
    ld hl, TxtKipThinks
    jp SetStatus
.notKip
    cp CTRL_REMOTE
    jr nz, .human
    ld a, PH_REMOTE
    ld [wPhase], a
    ld hl, TxtPartnerMove
    jp SetStatus
.human
    ld a, PH_HUMAN
    ld [wPhase], a
    ld hl, TxtYourMove
    ld a, [wMode]
    cp MODE_2P
    jr nz, .status
    ld hl, TxtRedMove
    ld a, [wTurn]
    cp RED
    jr z, .status
    ld hl, TxtGoldMove
.status
    ld a, [wMoveJumps]
    and a
    jr z, .set
    ld hl, TxtMustJump
    ld a, [wMode]
    cp MODE_2P
    jr nz, .set
    ld hl, TxtRedJump
    ld a, [wTurn]
    cp RED
    jr z, .set
    ld hl, TxtGoldJump
.set
    jp SetStatus

; Controller: a = side. Returns a = CTRL_HUMAN, CTRL_KIP or CTRL_REMOTE.
Controller:
    ld b, a
    ld a, [wMode]
    cp MODE_LAB
    jr z, .kip              ; the Lab: Kip plays both sides
    cp MODE_2P
    jr z, .human
    cp MODE_KIP
    jr nz, .link
    ld a, b                 ; vs Kip: you're Red, Kip is Gold
    cp GOLD
    jr z, .kip
.human
    ld a, CTRL_HUMAN
    ret
.kip
    ld a, CTRL_KIP
    ret
.link
    cp MODE_HOST            ; the host plays Red, the guest plays Gold
    ld a, RED
    jr z, .mine
    ld a, GOLD
.mine
    cp b
    jr z, .human
    ld a, CTRL_REMOTE
    ret

; ===========================================================================
; Every frame

CheckersUpdate::
    ld a, [wPhase]
    ld hl, PhaseTable
    jp CallFromTable
PhaseTable:
    dw HumanTurn, KipTurn, RemoteTurn, OverUpdate, PauseUpdate

; --- a player on this device ---
HumanTurn:
    call CheckPartnerQuit
    ret c
    ldh a, [hPressed]
    bit PADB_START, a
    jp nz, OpenPause
    bit PADB_SELECT, a
    jr z, .noHints
    ld a, [wHints]          ; Select: show or hide which pieces can move
    xor 1
    ld [wHints], a
    ld a, SFX_MENU
    call PlaySfx
    call DrawBoard
.noHints
    call MoveCursor
    ldh a, [hPressed]
    bit PADB_B, a
    jr z, .noB
    ld a, [wForced]         ; B drops the picked piece (not in the middle of a jump)
    cp NO_SQUARE
    jr nz, .noB
    ld a, [wSelected]
    cp NO_SQUARE
    jr z, .noB
    ld a, NO_SQUARE
    ld [wSelected], a
    ld a, SFX_MENU
    call PlaySfx
    call DrawBoard
.noB
    ldh a, [hPressed]
    bit PADB_A, a
    jp z, ShowBoardCursor
    ; A: what's under the cursor?
    call CursorSquare       ; a = square
    ld [wHopTo], a
    ; a target of the picked piece? Then move there.
    ld a, [wSelected]
    cp NO_SQUARE
    jr z, .pick
    ld [wHopFrom], a
    ld a, [wHopTo]
    ld e, a
    ld a, [wHopFrom]
    ld d, a
    call FindHop
    jr nc, .pick
    call HideCursor
    jp MakeHop
.pick
    ; a piece that can move? Then pick it.
    ld a, [wForced]
    cp NO_SQUARE
    jr nz, .refuse          ; mid-jump: only the jumping piece may move
    ld a, [wHopTo]
    call CanMoveFrom
    jr nc, .refuse
    ld a, [wHopTo]
    ld [wSelected], a
    ld a, SFX_SELECT
    call PlaySfx
    call DrawBoard
    jp ShowBoardCursor
.refuse
    ld a, SFX_BAD
    call PlaySfx
    ld a, [wMoveJumps]      ; tell them why
    and a
    ld hl, TxtCantMove
    jr z, .why
    ld hl, TxtMustJump
.why
    call SetStatus
    call DrawStatus
    jp ShowBoardCursor

; --- Kip's turn ---
KipTurn:
    call HideCursor
    ld hl, wKipTimer
    dec [hl]
    ret nz
    call ChooseKipHop
    jp MakeHop

; --- the link partner's turn ---
RemoteTurn:
    call HideCursor
    call CheckPartnerQuit
    ret c
    ldh a, [hPressed]
    bit PADB_START, a
    jp nz, OpenPause
    ld a, [wLinkInFull]
    and a
    ret z
    ld a, [wLinkInType]
    cp LT_MOVE
    jr nz, .take            ; anything else is ignored here
    ld a, [wLinkInA]
    ld [wHopFrom], a
    ld d, a
    ld a, [wLinkInB]
    and $3F                 ; bit 7 says "jumps again": we work that out ourselves
    ld [wHopTo], a
    ld e, a
    call LinkTake
    call FindHop            ; never trust a move without checking it
    jp c, MakeHop
    ld hl, TxtLinkError
    call SetStatus
    ld a, PH_OVER
    ld [wPhase], a
    jp DrawStatus
.take
    jp LinkTake

; CheckPartnerQuit: in link play, a QUIT message ends the game. Carry set if so.
CheckPartnerQuit:
    call IsLinkMode
    jr nc, .no
    ld a, [wLinkInFull]
    and a
    jr z, .no
    ld a, [wLinkInType]
    cp LT_QUIT
    jr nz, .no
    call LinkTake
    call LinkStop
    call HideCursor
    ld a, PH_OVER
    ld [wPhase], a
    ld hl, TxtPartnerLeft
    call SetStatus
    call DrawStatus
    scf
    ret
.no
    and a
    ret

; ===========================================================================
; Making a hop (the same for a player, Kip, or the link partner)

; MakeHop: do the hop wHopFrom -> wHopTo, then continue or end the turn.
MakeHop:
    call ApplyHop
    ld a, [wHopJumped]
    and a
    ld a, SFX_MOVE
    jr z, .sfx
    ld a, SFX_CAPTURE
.sfx
    call PlaySfx
    ld a, [wHopCrowned]
    and a
    jr z, .noCrown
    ld a, SFX_KING
    call PlaySfx
.noCrown
    ; can the same piece jump again? (not after a plain step or being crowned)
    xor a
    ld [wMoveCount], a
    ld a, [wHopJumped]
    and a
    jr z, .decided
    ld a, [wHopCrowned]
    and a
    jr nz, .decided
    ld a, [wHopTo]
    ld [wGenOnly], a
    ld a, [wTurn]
    ld [wGenSide], a
    call GenHops
.decided
    ; tell the link partner, if this side is ours
    ld a, [wTurn]
    call Controller
    cp CTRL_HUMAN
    jr nz, .sent
    call IsLinkMode
    jr nc, .sent
    ld a, [wHopFrom]
    ld b, a
    ld a, [wMoveCount]
    and a
    ld a, [wHopTo]
    jr z, .last
    or $80                  ; "I jump again"
.last
    ld c, a
    ld a, LT_MOVE
    call LinkSend
.sent
    ld a, [wMoveCount]
    and a
    jr z, EndTurn
    ; jump again with the same piece
    ld a, [wHopTo]
    ld [wForced], a
    ld [wSelected], a
    call SetPhaseForTurn
    ld a, [wPhase]
    cp PH_HUMAN
    jr nz, .notHuman
    ld hl, TxtJumpAgain
    call SetStatus
.notHuman
    call ForcedCursor
    jp DrawAll

EndTurn:
    ld hl, wQuiet           ; draw rule
    ld a, [wHopJumped]
    and a
    jr z, .quiet
    ld [hl], 0
    jr .swap
.quiet
    inc [hl]
    ld a, [hl]
    cp DRAW_LIMIT
    jr c, .swap
    xor a                   ; nobody wins
    jp GameOver
.swap
    ld a, [wTurn]
    xor RED ^ GOLD
    ld [wTurn], a
    jp BeginTurn

; ForcedCursor: put the cursor on the piece that must keep jumping.
ForcedCursor:
    ld a, [wHopTo]
    call SquareToView
    ld a, b
    ld [wCurRow], a
    ld a, c
    ld [wCurCol], a
    ret

; IsLinkMode: carry set if this is a link game (host or join).
IsLinkMode:
    ld a, [wMode]
    cp MODE_HOST
    jr z, .yes
    cp MODE_JOIN
    jr z, .yes
    and a
    ret
.yes
    scf
    ret

; ===========================================================================
; Game over and pause

; GameOver: a = winner (RED, GOLD) or 0 for a draw.
GameOver:
    ld [wWinner], a
    ld a, PH_OVER
    ld [wPhase], a
    call HideCursor
    ld a, NO_SQUARE
    ld [wSelected], a
    ld a, [wWinner]
    and a
    jr nz, .won
    ld hl, TxtDraw
    jr .show
.won
    ; who won, in this mode's words, and a tune: Kip's motif when Kip wins
    ld a, [wMode]
    cp MODE_2P
    jr z, .colours
    cp MODE_LAB
    jr z, .colours
    ld a, [wWinner]
    call Controller
    cp CTRL_HUMAN
    jr z, .youWin
    cp CTRL_KIP
    jr nz, .partner
    ld hl, TxtKipWins
    push hl
    call PlayKipMotif
    pop hl
    jr .show
.partner
    ld hl, TxtPartnerWins
    jr .show
.youWin
    ld hl, TxtYouWin
    push hl
    call PlayPop
    pop hl
    jr .show
.colours
    push hl
    call PlayPop
    pop hl
    ld hl, TxtRedWins
    ld a, [wWinner]
    cp RED
    jr z, .show
    ld hl, TxtGoldWins
.show
    call SetStatus
    ld a, LAB_REST
    ld [wKipTimer], a
    jp DrawAll

OverUpdate:
    ld a, [wMode]
    cp MODE_LAB
    jr nz, .notLab
    ldh a, [hPressed]       ; the Lab: B leaves, otherwise the next game starts by itself
    bit PADB_B, a
    jr nz, .menu
    ld hl, wKipTimer
    dec [hl]
    ret nz
    ld hl, wLabGames
    inc [hl]
    ld a, STATE_CHECKERS
    jp SetState
.notLab
    ldh a, [hPressed]
    and PADF_A | PADF_B | PADF_START
    ret z
    ; link games go back to the menu; others: A plays again, B goes back
    ld b, a
    call IsLinkMode
    jr c, .menu
    bit PADB_B, b
    jr nz, .menu
    ld a, SFX_SELECT
    call PlaySfx
    ld a, STATE_CHECKERS
    jp SetState
.menu
    call LeaveLink
    ld a, SFX_MENU
    call PlaySfx
    ld a, STATE_MODE
    jp SetState

; LeaveLink: in link play, say goodbye and let the link switch off shortly.
LeaveLink:
    call IsLinkMode
    ret nc
    ld a, [wLinkRole]
    and a
    ret z
    ld a, LT_QUIT
    ld b, 0
    ld c, 0
    call LinkSend
    ld a, 120
    jp LinkStopLater

OpenPause:
    ld a, [wPhase]
    ld [wKipTimer], a       ; remember what we were doing (Kip never pauses mid-think)
    ld a, PH_PAUSE
    ld [wPhase], a
    xor a
    ld [wPausePick], a
    call HideCursor
    ld a, SFX_MENU
    call PlaySfx
    jp DrawPause

PauseUpdate:
    ldh a, [hDirs]
    and PADF_UP | PADF_DOWN
    jr z, .noMove
    ld a, [wPausePick]
    xor 1
    ld [wPausePick], a
    ld a, SFX_MENU
    call PlaySfx
    call DrawPause
.noMove
    ldh a, [hPressed]
    bit PADB_START, a
    jr nz, .resume
    bit PADB_B, a
    jr nz, .resume
    bit PADB_A, a
    ret z
    ld a, [wPausePick]
    and a
    jr z, .resume
    ; quit to the menu
    call LeaveLink
    ld a, SFX_MENU
    call PlaySfx
    ld a, STATE_MODE
    jp SetState
.resume
    ld a, [wKipTimer]
    ld [wPhase], a
    ld a, SFX_MENU
    call PlaySfx
    jp DrawStatus

DrawPause:
    ld a, PAL_PICK
    ldh [hTextPal], a
    ld b, 0
    ld c, 17
    ld de, TxtResume
    ld a, [wPausePick]
    and a
    jr z, .show
    ld de, TxtQuit
.show
    jp PrintLine

; ===========================================================================
; Rules: listing legal hops

; GenHops: fill wMoves with every legal hop for side wGenSide. If wGenOnly is a
; square, only that piece is checked and only jumps count (a multi-jump in
; progress). Jumps are a must, so if any jump exists only jumps are listed.
GenHops:
    xor a
    ld [wMoveCount], a
    ld [wMoveJumps], a
    inc a
    ld [wGenJumps], a       ; first look for jumps
    call GenPass
    ld a, [wMoveCount]
    and a
    jr z, .noJumps
    ld a, 1
    ld [wMoveJumps], a
    ret
.noJumps
    ld a, [wGenOnly]
    cp NO_SQUARE
    ret nz                  ; a multi-jump with no more jumps: nothing to list
    xor a
    ld [wGenJumps], a       ; then plain steps
    ; fall through

; GenPass: check every square once (jumps or plain steps, see wGenJumps).
GenPass:
    xor a
    ld [wGSq], a
.square
    ld a, [wGSq]
    ld l, a
    ld h, HIGH(wBoard)      ; wBoard starts on a 256-byte boundary: l = square
    ld a, [hl]
    ld [wGPiece], a
    and RED | GOLD
    ld b, a
    ld a, [wGenSide]
    cp b
    jr nz, .next            ; not this side's piece
    ld a, [wGenOnly]
    cp NO_SQUARE
    jr z, .check
    ld b, a
    ld a, [wGSq]
    cp b
    jr nz, .next
.check
    call PieceDirs
.dir
    call TryDir
    ld hl, wGDir
    inc [hl]
    ld a, [wGDirEnd]
    cp [hl]
    jr nz, .dir
.next
    ld hl, wGSq
    inc [hl]
    ld a, [hl]
    cp 64
    jr nz, .square
    ret

; PieceDirs: which of the 4 diagonal directions (DirTable) wGPiece may use.
; Kings: all 4. Red men: the two "up" ones. Gold men: the two "down" ones.
PieceDirs:
    ld a, [wGPiece]
    ld b, 0
    ld c, 4
    bit 2, a
    jr nz, .set
    and RED | GOLD
    cp RED
    ld c, 2
    jr z, .set
    ld b, 2
    ld c, 4
.set
    ld a, b
    ld [wGDir], a
    ld a, c
    ld [wGDirEnd], a
    ret

; Directions as (row step, column step): up-left, up-right, down-left, down-right.
DirTable:
    db -1, -1,  -1, 1,  1, -1,  1, 1

; GetDir: a = direction number. Returns d = row step, e = column step.
GetDir:
    add a
    ld hl, DirTable
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ld d, [hl]
    inc hl
    ld e, [hl]
    ret

; TryDir: can piece wGSq go in direction wGDir? If so, add the hop.
TryDir:
    ld a, [wGDir]
    call GetDir
    ld a, [wGSq]
    call SquareToRC
    call Step
    ret nc                  ; off the board
    call RCToSquare
    ld l, a
    ld h, HIGH(wBoard)
    ld a, [wGenJumps]
    and a
    jr nz, .jump
    ld a, [hl]              ; plain step: the square must be empty
    and a
    ret nz
    ld a, l
    jp AddHop
.jump
    ld a, [hl]              ; there must be an enemy piece to jump over...
    and RED | GOLD
    ret z
    ld [wGTmp], a
    ld a, [wGenSide]
    ld hl, wGTmp
    cp [hl]
    ret z
    call Step               ; ...and an empty square behind it
    ret nc
    call RCToSquare
    ld l, a
    ld h, HIGH(wBoard)
    ld a, [hl]
    and a
    ret nz
    ld a, l
    ; fall through

; AddHop: add (wGSq -> a) to wMoves.
AddHop:
    ld e, a
    ld a, [wMoveCount]
    add a
    ld l, a
    ld h, HIGH(wMoves)
    ld a, [wGSq]
    ld [hli], a
    ld [hl], e
    ld hl, wMoveCount
    inc [hl]
    ret

; Step: b = row, c = column; move one square by d (rows), e (columns).
; Returns carry set if the new square is still on the board.
Step:
    ld a, b
    add d
    ld b, a
    cp 8                    ; rows 0-7 are on the board (a negative row reads as 255)
    ret nc
    ld a, c
    add e
    ld c, a
    cp 8
    ret

; SquareToRC: a = square. Returns b = row, c = column.
SquareToRC:
    ld b, a
    and 7
    ld c, a
    ld a, b
    srl a
    srl a
    srl a
    ld b, a
    ret

; RCToSquare: b = row, c = column. Returns a = square.
RCToSquare:
    ld a, b
    add a
    add a
    add a
    add c
    ret

; IsDark: a = square. Carry set if it's a dark (playable) square: row + column odd.
IsDark:
    push bc
    call SquareToRC
    ld a, b
    add c
    rra                     ; bit 0 into carry
    pop bc
    ret

; FindHop: d = from, e = to. Carry set if that hop is in wMoves.
FindHop:
    ld a, [wMoveCount]
    and a
    ret z                   ; (and clears carry)
    ld b, a
    ld hl, wMoves
.loop
    ld a, [hli]
    cp d
    jr nz, .skip
    ld a, [hl]
    cp e
    jr nz, .skip
    scf
    ret
.skip
    inc hl
    dec b
    jr nz, .loop
    and a
    ret

; CanMoveFrom: a = square. Carry set if some hop in wMoves starts there.
CanMoveFrom:
    ld d, a
    ld a, [wMoveCount]
    and a
    ret z
    ld b, a
    ld hl, wMoves
.loop
    ld a, [hli]
    inc hl
    cp d
    jr z, .yes
    dec b
    jr nz, .loop
    and a
    ret
.yes
    scf
    ret

; ApplyHop: move the piece wHopFrom -> wHopTo, remove a jumped piece, crown.
ApplyHop:
    xor a
    ld [wHopJumped], a
    ld [wHopCrowned], a
    ld h, HIGH(wBoard)
    ld a, [wHopFrom]
    ld l, a
    ld b, [hl]
    ld [hl], 0
    ld a, [wHopTo]
    ld l, a
    ld [hl], b
    ; a jump moves 2 rows, so the squares differ by 14 or 18 (a step: 7 or 9)
    ld a, [wHopFrom]
    ld c, a
    ld a, [wHopTo]
    sub c
    jr nc, .positive
    cpl
    inc a
.positive
    cp 10
    jr c, .crown
    ld a, [wHopFrom]        ; the jumped piece is halfway between
    ld c, a
    ld a, [wHopTo]
    add c
    srl a
    ld l, a
    ld [hl], 0
    ld a, 1
    ld [wHopJumped], a
.crown
    ld a, [wHopTo]
    ld l, a
    ld a, [hl]
    bit 2, a
    ret nz                  ; already a king
    and RED | GOLD
    cp RED
    jr nz, .gold
    ld a, l                 ; Red is crowned on row 0 (squares 0-7)
    cp 8
    ret nc
    jr .crownIt
.gold
    ld a, l                 ; Gold on row 7 (squares 56-63)
    cp 56
    ret c
.crownIt
    set 2, [hl]
    ld a, 1
    ld [wHopCrowned], a
    ret

; ===========================================================================
; Kip, the computer player
;
; Kip tries every legal hop on a copy of the board and gives it points:
; +40 for a jump, +30 for being crowned, -45 if the piece can be jumped right
; after, -6 for moving a man off its back row, plus a little luck (0-15).
; Kip picks the hop with the most points. Simple, but it won't give pieces away
; for free, and it takes what you leave hanging.

ChooseKipHop:
    xor a
    ld [wBest], a
    ld [wBestIdx], a
    ld [wTryIdx], a
.try
    ; this hop
    ld a, [wTryIdx]
    add a
    ld l, a
    ld h, HIGH(wMoves)
    ld a, [hli]
    ld [wHopFrom], a
    ld a, [hl]
    ld [wHopTo], a
    ; save the board, try the hop
    ld hl, wBoardSave
    ld de, wBoard
    ld bc, 64
    call CopyBytes
    ld a, 64
    ld [wScore], a
    ; leaving the back row costs a little (it guards against enemy kings)
    ld h, HIGH(wBoard)
    ld a, [wHopFrom]
    ld l, a
    bit 2, [hl]
    jr nz, .notBack
    ld a, [wTurn]
    cp GOLD
    ld a, l
    jr nz, .redBack
    cp 8                    ; Gold's back row is row 0
    jr nc, .notBack
    jr .back
.redBack
    cp 56                   ; Red's back row is row 7
    jr c, .notBack
.back
    ld a, [wScore]
    sub 6
    ld [wScore], a
.notBack
    call ApplyHop
    ld a, [wHopJumped]
    and a
    jr z, .noJump
    ld a, [wScore]
    add 40
    ld [wScore], a
.noJump
    ld a, [wHopCrowned]
    and a
    jr z, .noCrown
    ld a, [wScore]
    add 30
    ld [wScore], a
.noCrown
    ld a, [wHopTo]
    call IsAttacked
    jr nc, .safe
    ld a, [wScore]
    sub 45
    ld [wScore], a
.safe
    call Random
    and 15
    ld b, a
    ld a, [wScore]
    add b
    ld [wScore], a
    ; put the board back
    ld hl, wBoard
    ld de, wBoardSave
    ld bc, 64
    call CopyBytes
    ; best so far?
    ld a, [wBest]
    ld b, a
    ld a, [wScore]
    cp b
    jr c, .notBest
    jr z, .notBest
    ld [wBest], a
    ld a, [wTryIdx]
    ld [wBestIdx], a
.notBest
    ld hl, wTryIdx
    inc [hl]
    ld a, [wMoveCount]
    cp [hl]
    jp nz, .try
    ; the winner
    ld a, [wBestIdx]
    add a
    ld l, a
    ld h, HIGH(wMoves)
    ld a, [hli]
    ld [wHopFrom], a
    ld a, [hl]
    ld [wHopTo], a
    ret

; IsAttacked: a = square with a piece on it. Carry set if an enemy piece could
; jump it right now: an enemy on one side, an empty square on the other, and the
; enemy allowed to move that way (men only go forward).
IsAttacked:
    ld [wAtSq], a
    ld l, a
    ld h, HIGH(wBoard)
    ld a, [hl]
    and RED | GOLD
    ret z
    xor RED ^ GOLD
    ld [wAtEnemy], a
    xor a
    ld [wAtDir], a
.dir
    ld a, [wAtDir]
    call GetDir
    ; landing square: one step on in this direction, must be empty
    ld a, [wAtSq]
    call SquareToRC
    call Step
    jr nc, .next
    call RCToSquare
    ld l, a
    ld h, HIGH(wBoard)
    ld a, [hl]
    and a
    jr nz, .next
    ; attacker: one step back the other way
    ld a, d
    cpl
    inc a
    ld d, a
    ld a, e
    cpl
    inc a
    ld e, a
    ld a, [wAtSq]
    call SquareToRC
    call Step
    jr nc, .next
    call RCToSquare
    ld l, a
    ld h, HIGH(wBoard)
    ld a, [hl]
    ld b, a
    and RED | GOLD
    ld c, a
    ld a, [wAtEnemy]
    cp c
    jr nz, .next
    bit 2, b
    jr nz, .yes             ; kings jump any way
    ; d is now minus the attacker's row step. Red men move up (row step -1).
    ld a, c
    cp RED
    ld a, d
    jr nz, .goldMan
    cp 1
    jr z, .yes
    jr .next
.goldMan
    cp -1 & $FF
    jr z, .yes
.next
    ld hl, wAtDir
    inc [hl]
    ld a, [hl]
    cp 4
    jr nz, .dir
    and a
    ret
.yes
    scf
    ret

; ===========================================================================
; Cursor and board <-> screen

; MoveCursor: D-pad moves the cursor (it stops at the edges).
MoveCursor:
    ldh a, [hDirs]
    and a
    ret z
    ld b, a
    ld hl, wCurCol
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
    ld hl, wCurRow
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
    ld a, [wCurCol]
    swap a                  ; * 16 pixels
    ld b, a
    ld a, [wCurRow]
    swap a
    add 8                   ; the board starts one tile down
    ld c, a
    jp ShowCursor

; CursorSquare: returns a = the board square under the cursor.
CursorSquare:
    ld a, [wCurRow]
    ld b, a
    ld a, [wCurCol]
    ld c, a
    call RCToSquare
    ; fall through

; ViewFlip: a = square as seen on screen <-> square on the board. When Gold's
; player is on this device the board is upside down: square 63 - a.
ViewFlip:
    ld b, a
    ld a, [wFlip]
    and a
    ld a, b
    ret z
    cpl                     ; 63 - a, for a = 0-63
    and 63
    ret

; SquareToView: a = board square. Returns b = screen row, c = column.
SquareToView:
    call ViewFlip
    jp SquareToRC

; ===========================================================================
; Drawing

; DrawFrame: everything that doesn't change during a game.
DrawFrame:
    ld a, PAL_TEXT
    ldh [hTextPal], a
    ld b, 0
    ld c, 0
    ld de, TxtCheckers
    call PrintAt
    ld a, [wMode]
    add a
    ld hl, ModeTags
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ld a, [hli]
    ld d, [hl]
    ld e, a
    ld b, 11
    ld c, 0
    call PrintAt
    ld b, 16
    ld c, 2
    ld de, TxtTurn
    call PrintAt
    ld b, 16
    ld c, 7
    ld de, TxtRed
    call PrintAt
    ld b, 16
    ld c, 10
    ld de, TxtGold
    ld a, [wMode]
    and a                   ; MODE_KIP: Kip plays Gold
    jr nz, .gold
    ld de, TxtKip
.gold
    call PrintAt
    ld a, PAL_KIP           ; Kip, keeping an eye on the game
    ldh [hTextPal], a
    ld b, 17
    ld c, 13
    ld a, T_KIP
    jp Put2x2

ModeTags:
    dw TxtTagKip, TxtTag2P, TxtTagLink, TxtTagLink, TxtTagLab

; DrawAll: board, side panel and status line.
DrawAll:
    call DrawBoard
    call DrawPanel
    jp DrawStatus

; DrawBoard: all 64 squares, with highlights.
DrawBoard:
    call MakeMarks
    xor a
    ld [wGSq], a            ; borrowed as "square on screen" (0-63)
.square
    ld a, [wGSq]
    call ViewFlip
    ld l, a
    ld h, HIGH(wMark)
    ld e, [hl]              ; this square's marks
    ld h, HIGH(wBoard)
    ld d, [hl]              ; this square's piece
    call IsDark
    ld a, PAL_LIGHT
    ld b, T_BLANK
    jr nc, .draw
    ; dark square: colour by the piece's owner (empty squares look the same)
    ld a, d
    and RED | GOLD
    cp GOLD
    ld a, PAL_RED
    jr nz, .owner
    ld a, PAL_GOLD
.owner
    ld c, a
    ld a, e
    and a
    ld a, c
    jr z, .noLight
    add PAL_RED_HI - PAL_RED
.noLight
    ld b, T_BLANK
    bit 0, d
    jr nz, .piece
    bit 1, d
    jr z, .draw
.piece
    ld b, T_MAN
    bit 2, d
    jr z, .draw
    ld b, T_KING
.draw
    ldh [hTextPal], a
    ld a, [wGSq]            ; screen position: column * 2, 1 + row * 2
    and 7
    add a
    ld d, a
    ld a, [wGSq]
    and $38
    rrca
    rrca
    inc a
    ld c, a
    ld a, b
    ld b, d
    cp T_BLANK
    jr nz, .big
    ; a blank square: same blank tile in all four spots
    push bc
    call PutTile
    pop bc
    inc b
    push bc
    xor a
    call PutTile
    pop bc
    inc c
    push bc
    xor a
    call PutTile
    pop bc
    dec b
    xor a
    call PutTile
    jr .next
.big
    call Put2x2
.next
    ld hl, wGSq
    inc [hl]
    ld a, [hl]
    cp 64
    jr nz, .square
    ret

; MakeMarks: which squares light up. The picked piece and where it can go; or,
; with hints on, every piece that can move.
MakeMarks:
    ld hl, wMark
    ld bc, 64
    xor a
    call FillBytes
    ld a, [wPhase]
    cp PH_HUMAN
    ret nz
    ld a, [wMoveCount]
    and a
    ret z
    ld c, a
    ld de, wMoves
.loop
    ld a, [de]              ; from
    inc de
    ld l, a
    ld h, HIGH(wMark)
    ld a, [wSelected]
    cp NO_SQUARE
    jr z, .hint
    cp l
    jr nz, .skip
    ld [hl], 1              ; the picked piece...
    ld a, [de]
    ld l, a
    ld [hl], 2              ; ...and where it can go
    jr .skip
.hint
    ld a, [wHints]
    and a
    jr z, .skip
    ld [hl], 1
.skip
    inc de
    dec c
    jr nz, .loop
    ret

; DrawPanel: whose turn, and how many pieces each side has.
DrawPanel:
    ld a, [wTurn]           ; a piece in the turn player's colour
    cp RED
    ld a, PAL_RED
    jr z, .pal
    ld a, PAL_GOLD
.pal
    ldh [hTextPal], a
    ld b, 17
    ld c, 3
    ld a, T_MAN
    call Put2x2
    ld a, PAL_TEXT
    ldh [hTextPal], a
    ld a, RED
    call CountPieces
    ld b, 17
    ld c, 8
    call PrintNum2
    ld a, GOLD
    call CountPieces
    ld b, 17
    ld c, 11
    jp PrintNum2

; CountPieces: a = side. Returns a = how many pieces it has.
CountPieces:
    ld d, a
    ld e, 0
    ld hl, wBoard
    ld b, 64
.loop
    ld a, [hli]
    and RED | GOLD
    cp d
    jr nz, .skip
    inc e
.skip
    dec b
    jr nz, .loop
    ld a, e
    ret

; SetStatus: hl = text for the bottom line.
SetStatus:
    ld a, l
    ld [wStatus], a
    ld a, h
    ld [wStatus + 1], a
    ret

DrawStatus:
    ld a, PAL_TEXT
    ldh [hTextPal], a
    ld a, [wPhase]
    cp PH_OVER
    jr nz, .text
    ld a, PAL_PICK
    ldh [hTextPal], a
.text
    ld a, [wStatus]
    ld e, a
    ld a, [wStatus + 1]
    ld d, a
    ld b, 0
    ld c, 17
    jp PrintLine

; ===========================================================================
; Texts
TxtTagKip:      db "   VS KIP", STR_END
TxtTag2P:       db "2 PLAYERS", STR_END
TxtTagLink:     db "     LINK", STR_END
TxtTagLab:      db "      LAB", STR_END
TxtTurn:        db "TURN", STR_END
TxtRed:         db "RED", STR_END
TxtGold:        db "GOLD", STR_END
TxtKip:         db "KIP", STR_END
TxtYourMove:    db "YOUR MOVE", STR_END
TxtRedMove:     db "RED'S MOVE", STR_END
TxtGoldMove:    db "GOLD'S MOVE", STR_END
TxtMustJump:    db "YOU MUST JUMP!", STR_END
TxtRedJump:     db "RED MUST JUMP!", STR_END
TxtGoldJump:    db "GOLD MUST JUMP!", STR_END
TxtJumpAgain:   db "JUMP AGAIN!", STR_END
TxtCantMove:    db "THAT ONE CAN'T MOVE", STR_END
TxtKipThinks:   db "KIP IS THINKING...", STR_END
TxtPartnerMove: db "PARTNER'S MOVE...", STR_END
TxtKipWins:     db "KIP WINS! A AGAIN", STR_END
TxtYouWin:      db "YOU WIN! A AGAIN", STR_END
TxtRedWins:     db "RED WINS! A AGAIN", STR_END
TxtGoldWins:    db "GOLD WINS! A AGAIN", STR_END
TxtPartnerWins: db "PARTNER WINS!", STR_END
TxtDraw:        db "A DRAW! A AGAIN", STR_END
TxtPartnerLeft: db "PARTNER LEFT. A MENU", STR_END
TxtLinkError:   db "LINK ERROR. A MENU", STR_END
TxtResume:      db "> RESUME    QUIT", STR_END
TxtQuit:        db "  RESUME  > QUIT", STR_END
