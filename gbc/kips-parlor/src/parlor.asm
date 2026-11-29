; The turn rules shared by Reversi, Dots and boxes and Four in a row: who moves
; each side (you, Kip, a friend on the same device, or the link partner), the
; status line, game over, play again, and the pause menu. Each game keeps its own
; board, rules and drawing, and calls these routines.
;
; How a game uses this:
;   1. On entry, set wPState (its own screen number) and wPDrawAll (its routine
;      that redraws everything), set wPTurn = RED, then call PStartTurn.
;   2. Its update picks a routine by wPPhase: its own HumanTurn, KipTurn and
;      RemoteTurn, then POverUpdate and PPauseUpdate from here.
;   3. When a move is made it calls PSendMove (tells the link partner if this side
;      is played on this device), and PGameOver when the game ends.

INCLUDE "hardware.inc"
INCLUDE "tiles.inc"
INCLUDE "game.inc"
INCLUDE "link.inc"
INCLUDE "parlor.inc"

SECTION "Parlor vars", WRAM0
wPTurn::      db   ; RED or GOLD: whose turn it is
wPPhase::     db   ; PH_* (parlor.inc)
wPTimer::     db   ; frames left: Kip's thinking, a pause, or the Lab's rest
wPSaved:      db   ; the phase to go back to when the pause menu closes
wPWinner::    db   ; RED, GOLD, or 0 for a draw
wPPausePick:  db   ; 0 = resume, 1 = quit
wPStatus:     dw   ; text on the bottom line
wPDrawAll::   dw   ; the game's "redraw everything" routine
wPState::     db   ; the game's own screen (STATE_*), for "play again"

SECTION "Parlor", ROMX

; PCallDrawAll: run the game's own redraw routine.
PCallDrawAll::
    ld a, [wPDrawAll]
    ld l, a
    ld a, [wPDrawAll + 1]
    ld h, a
    jp hl

; PController: a = side. Returns a = CTRL_HUMAN, CTRL_KIP or CTRL_REMOTE.
PController::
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

; PIsLink: carry set if this is a link game (host or join).
PIsLink::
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

; PStartTurn: decide who moves wPTurn now (sets wPPhase, Kip's thinking time and
; the status line). Returns a = the new phase.
PStartTurn::
    ld a, [wPTurn]
    call PController
    cp CTRL_KIP
    jr nz, .notKip
    ld a, PH_KIP
    ld [wPPhase], a
    ld a, [wMode]
    cp MODE_LAB
    ld a, KIP_DELAY
    jr nz, .delay
    ld a, LAB_DELAY
.delay
    ld [wPTimer], a
    ld hl, TxtKipThinks
    jr .set
.notKip
    cp CTRL_REMOTE
    jr nz, .human
    ld a, PH_REMOTE
    ld [wPPhase], a
    ld hl, TxtPartnerMove
    jr .set
.human
    ld a, PH_HUMAN
    ld [wPPhase], a
    ld hl, TxtYourMove
    ld a, [wMode]
    cp MODE_2P
    jr nz, .set
    ld hl, TxtRedMove       ; two players: say whose turn it is by colour
    ld a, [wPTurn]
    cp RED
    jr z, .set
    ld hl, TxtGoldMove
.set
    call PSetStatus
    ld a, [wPPhase]
    ret

; PKipReady: count down Kip's thinking time. Zero flag set when it's time to move.
PKipReady::
    call HideCursor
    ld hl, wPTimer
    dec [hl]
    ret

; PSwapTurn: the other side's turn.
PSwapTurn::
    ld a, [wPTurn]
    xor RED ^ GOLD
    ld [wPTurn], a
    ret

; ---------------------------------------------------------------------------
; Link play

; PSendMove: b, c = the move. If this side is played on this device in a link
; game, send it to the partner as a MOVE message (A = b, B = c).
PSendMove::
    push bc
    ld a, [wPTurn]
    call PController
    pop bc
    cp CTRL_HUMAN
    ret nz
    call PIsLink
    ret nc
    ld a, LT_MOVE
    jp LinkSend

; PRemoteWait: call every frame of the partner's turn. Handles their QUIT and
; our Start (pause). Returns carry set with b = A, c = B when their move arrived.
PRemoteWait::
    call HideCursor
    call PCheckQuit
    jr c, .none
    ldh a, [hPressed]
    bit PADB_START, a
    jr z, .inbox
    call POpenPause
    jr .none
.inbox
    ld a, [wLinkInFull]
    and a
    jr z, .none
    ld a, [wLinkInType]
    cp LT_MOVE
    jr nz, .other           ; anything else is ignored here
    ld a, [wLinkInA]
    ld b, a
    ld a, [wLinkInB]
    ld c, a
    push bc
    call LinkTake
    pop bc
    scf
    ret
.other
    call LinkTake
.none
    and a
    ret

; PLinkError: the partner sent a move that isn't legal. Stop the game.
PLinkError::
    ld hl, TxtLinkError
    call PSetStatus
    ld a, PH_OVER
    ld [wPPhase], a
    jp PDrawStatus

; PCheckQuit: in link play, a QUIT message ends the game. Carry set if so.
PCheckQuit::
    call PIsLink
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
    ld [wPPhase], a
    ld hl, TxtPartnerLeft
    call PSetStatus
    call PDrawStatus
    scf
    ret
.no
    and a
    ret

; PLeaveLink: in link play, say goodbye and let the link switch off shortly.
PLeaveLink::
    call PIsLink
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

; ---------------------------------------------------------------------------
; Game over

; PGameOver: a = winner (RED or GOLD) or 0 for a draw.
PGameOver::
    ld [wPWinner], a
    ld a, PH_OVER
    ld [wPPhase], a
    call HideCursor
    ld a, [wPWinner]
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
    ld a, [wPWinner]
    call PController
    cp CTRL_HUMAN
    jr z, .youWin
    cp CTRL_KIP
    jr nz, .partner
    call PlayKipMotif
    ld hl, TxtKipWins
    jr .show
.partner
    ld hl, TxtPartnerWins
    jr .show
.youWin
    call PlayPop
    ld hl, TxtYouWin
    jr .show
.colours
    call PlayPop
    ld hl, TxtRedWins
    ld a, [wPWinner]
    cp RED
    jr z, .show
    ld hl, TxtGoldWins
.show
    call PSetStatus
    ld a, LAB_REST
    ld [wPTimer], a
    jp PCallDrawAll

; POverUpdate: after the game. A plays again, B goes back. Link games go back to
; the menu. The Lab starts the next game by itself.
POverUpdate::
    ld a, [wMode]
    cp MODE_LAB
    jr nz, .notLab
    ldh a, [hPressed]
    bit PADB_B, a
    jr nz, .menu
    ld hl, wPTimer
    dec [hl]
    ret nz
    ld hl, wLabGames        ; the Lab's counter (the tests check it goes up)
    inc [hl]
    ld a, [wPState]
    jp SetState
.notLab
    ldh a, [hPressed]
    and PADF_A | PADF_B | PADF_START
    ret z
    ld b, a
    call PIsLink
    jr c, .menu
    bit PADB_B, b
    jr nz, .menu
    ld a, SFX_SELECT
    call PlaySfx
    ld a, [wPState]
    jp SetState
.menu
    call PLeaveLink
    ld a, SFX_MENU
    call PlaySfx
    ld a, STATE_MODE
    jp SetState

; ---------------------------------------------------------------------------
; Pause menu (Start): resume or quit

POpenPause::
    ld a, [wPPhase]
    ld [wPSaved], a         ; remember what we were doing
    ld a, PH_PAUSE
    ld [wPPhase], a
    xor a
    ld [wPPausePick], a
    call HideCursor
    ld a, SFX_MENU
    call PlaySfx
    jr DrawPause

PPauseUpdate::
    ldh a, [hDirs]
    and PADF_UP | PADF_DOWN | PADF_LEFT | PADF_RIGHT
    jr z, .noMove
    ld a, [wPPausePick]
    xor 1
    ld [wPPausePick], a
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
    ld a, [wPPausePick]
    and a
    jr z, .resume
    call PLeaveLink         ; quit to the menu
    ld a, SFX_MENU
    call PlaySfx
    ld a, STATE_MODE
    jp SetState
.resume
    ld a, [wPSaved]
    ld [wPPhase], a
    ld a, SFX_MENU
    call PlaySfx
    jp PCallDrawAll

DrawPause:
    ld a, PAL_PICK
    ldh [hTextPal], a
    ld b, 0
    ld c, 17
    ld de, TxtResume
    ld a, [wPPausePick]
    and a
    jr z, .show
    ld de, TxtQuit
.show
    jp PrintLine

; ---------------------------------------------------------------------------
; Status line and frame

; PSetStatus: hl = text for the bottom line (drawn by PDrawStatus).
PSetStatus::
    ld a, l
    ld [wPStatus], a
    ld a, h
    ld [wPStatus + 1], a
    ret

PDrawStatus::
    ld a, PAL_TEXT
    ldh [hTextPal], a
    ld a, [wPPhase]
    cp PH_OVER
    jr nz, .text
    ld a, PAL_PICK          ; the result shows in gold
    ldh [hTextPal], a
.text
    ld a, [wPStatus]
    ld e, a
    ld a, [wPStatus + 1]
    ld d, a
    ld b, 0
    ld c, 17
    jp PrintLine

; PDrawFrame: de = the game's name. Draws what stays put during a game: the
; name, the mode (right-aligned on the top line) and the side panel.
PDrawFrame::
    ld a, PAL_TEXT
    ldh [hTextPal], a
    ld b, 0
    ld c, 0
    call PrintAt
    ld a, [wMode]
    add a
    ld hl, TagTable
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ld a, [hli]
    ld d, [hl]
    ld e, a
    ; x = 20 - length, so the tag ends at the right edge
    ld h, d
    ld l, e
    ld b, 20
.len
    ld a, [hli]
    cp STR_END
    jr z, .put
    dec b
    jr .len
.put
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

TagTable:
    dw TxtTagKip, TxtTag2P, TxtTagLink, TxtTagLink, TxtTagLab

; PDrawPanel: b = Red's count, c = Gold's count (pieces, discs or boxes).
; Also shows a disc in the colour of whoever's turn it is.
PDrawPanel::
    push bc
    ld a, [wPTurn]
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
    pop bc
    push bc
    ld a, b
    ld b, 17
    ld c, 8
    call PrintNum2
    pop bc
    ld a, c
    ld b, 17
    ld c, 11
    jp PrintNum2

; ---------------------------------------------------------------------------
; Texts
TxtTagKip:      db "VS KIP", STR_END
TxtTag2P:       db "2P", STR_END
TxtTagLink:     db "LINK", STR_END
TxtTagLab:      db "LAB", STR_END
TxtTurn:        db "TURN", STR_END
TxtRed:         db "RED", STR_END
TxtGold:        db "GOLD", STR_END
TxtKip:         db "KIP", STR_END
TxtYourMove:    db "YOUR MOVE", STR_END
TxtRedMove:     db "RED'S MOVE", STR_END
TxtGoldMove:    db "GOLD'S MOVE", STR_END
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
