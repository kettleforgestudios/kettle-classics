; Menus for Kip's Parlor: the title (pick a game), the mode menu (vs Kip,
; 2 players, link) and the "waiting for your partner" screen.

INCLUDE "hardware.inc"
INCLUDE "tiles.inc"
INCLUDE "game.inc"
INCLUDE "link.inc"

DEF GAME_COUNT EQU 4
DEF MODE_COUNT EQU 4
DEF MENU_X     EQU 3        ; column of the menu arrow
DEF MENU_Y     EQU 8        ; row of the first menu line

SECTION "Menu vars", WRAM0
wMenuPick:: db   ; which line the arrow is on
wGamePick:: db   ; 0 checkers, 1 reversi, 2 dots and boxes, 3 four in a row
wMode::     db   ; MODE_* (game.inc)
wMenuCount: db   ; how many lines this menu has

SECTION "Menus", ROM0

; ---------------------------------------------------------------------------
; Title: pick one of the four games
TitleEnter::
    call HideSprites
    call ClearScreen
    ld a, PAL_TEXT
    ldh [hTextPal], a
    ld b, 4
    ld c, 1
    ld de, TxtTitle
    call PrintAt
    ld a, PAL_KIP           ; Kip, the host
    ldh [hTextPal], a
    ld b, 9
    ld c, 3
    ld a, T_KIP
    call Put2x2
    ld a, PAL_TEXT
    ldh [hTextPal], a
    ld b, 2
    ld c, 6
    ld de, TxtPickGame
    call PrintAt
    ld b, 1
    ld c, 15
    ld de, TxtTitleHelp
    call PrintAt
    ld b, 1
    ld c, 17
    ld de, TxtCopyright
    call PrintAt
    ld a, GAME_COUNT
    ld [wMenuCount], a
    ld a, [wGamePick]
    ld [wMenuPick], a
    ld hl, GameNames
    call DrawMenu
    jp ClearHelpLine

TitleUpdate::
    ld hl, GameNames
    call MenuMove
    ldh a, [hPressed]
    and PADF_A | PADF_START
    ret z
    ld a, [wMenuPick]
    ld [wGamePick], a
    ld a, SFX_SELECT
    call PlaySfx
    xor a
    ld [wMode], a
    ld a, STATE_MODE
    jp SetState

; ---------------------------------------------------------------------------
; Mode menu: vs Kip, 2 players, link host, link join
ModeEnter::
    call HideSprites
    call ClearScreen
    ld a, PAL_TEXT
    ldh [hTextPal], a
    call GameName           ; the game's name as the heading
    ld b, 3
    ld c, 1
    call PrintAt
    ld a, PAL_KIP
    ldh [hTextPal], a
    ld b, 2
    ld c, 3
    ld a, T_KIP
    call Put2x2
    ld a, PAL_TEXT
    ldh [hTextPal], a
    ld b, 5
    ld c, 4
    ld de, TxtKipAsks
    call PrintAt
    ld b, 1
    ld c, 15
    ld de, TxtModeHelp
    call PrintAt
    ld a, MODE_COUNT
    ld [wMenuCount], a
    ld a, [wMode]
    cp MODE_COUNT
    jr c, .pick
    xor a                   ; coming back from the Lab: start on the first line
.pick
    ld [wMenuPick], a
    ld hl, ModeNames
    call DrawMenu
    jp ClearHelpLine

ModeUpdate::
    ldh a, [hPressed]
    bit PADB_B, a
    jr z, .notBack
    ld a, SFX_MENU
    call PlaySfx
    ld a, STATE_TITLE
    jp SetState
.notBack
    bit PADB_SELECT, a      ; Select: the hidden Lab (Kip plays himself, for testing)
    jr z, .notLab
    ld a, SFX_SELECT
    call PlaySfx
    ld a, MODE_LAB
    ld [wMode], a
    jp StartGame
.notLab
    ld hl, ModeNames
    call MenuMove
    ldh a, [hPressed]
    and PADF_A | PADF_START
    ret z
    ld a, SFX_SELECT
    call PlaySfx
    ld a, [wMenuPick]
    ld [wMode], a
    cp MODE_HOST
    jr c, .local
    ld a, STATE_LINKWAIT
    jp SetState
.local
    jp StartGame

; ---------------------------------------------------------------------------
; Waiting for the link partner
LinkWaitEnter::
    call HideSprites
    call ClearScreen
    ld a, PAL_TEXT
    ldh [hTextPal], a
    call GameName
    ld b, 3
    ld c, 1
    call PrintAt
    ld a, PAL_KIP
    ldh [hTextPal], a
    ld b, 9
    ld c, 4
    ld a, T_KIP
    call Put2x2
    ld a, PAL_TEXT
    ldh [hTextPal], a
    ld b, 2
    ld c, 8
    ld de, TxtWaiting
    call PrintAt
    ld b, 2
    ld c, 10
    ld de, TxtHosting
    ld a, [wMode]
    cp MODE_HOST
    jr z, .role
    ld de, TxtJoining
.role
    call PrintAt
    ld b, 5
    ld c, 15
    ld de, TxtCancel
    call PrintAt
    ; start the link: the host drives the clock, the guest follows
    ld a, [wMode]
    cp MODE_HOST
    ld a, LINK_HOST
    jr z, .start
    ld a, LINK_GUEST
.start
    ld b, a                 ; the link game id is the menu line + 1 (link.inc)
    ld a, [wGamePick]
    inc a
    ld c, a
    ld a, b
    ld b, c
    jp LinkStart

LinkWaitUpdate::
    ldh a, [hPressed]
    bit PADB_B, a
    jr z, .wait
    call LinkStop
    ld a, SFX_MENU
    call PlaySfx
    ld a, STATE_MODE
    jp SetState
.wait
    ld a, [wLinkError]
    and a
    jr z, .noError
    ld a, PAL_PICK
    ldh [hTextPal], a
    ld b, 2
    ld c, 12
    ld de, TxtWrongGame
    jp PrintLine
.noError
    ldh a, [hLinkUp]
    and a
    ret z
    jp StartGame            ; both sides are here: play!

; StartGame: go to the picked game's screen.
StartGame:
    ld a, [wGamePick]
    add STATE_CHECKERS
    jp SetState

; GameName: returns de = the picked game's name.
GameName:
    ld a, [wGamePick]
    add a
    ld hl, GameNames
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ld a, [hli]
    ld d, [hl]
    ld e, a
    ret

; ---------------------------------------------------------------------------
; Menu helpers. A menu is a list of texts (hl), one per line from row MENU_Y,
; with an arrow on line wMenuPick. The picked line shows in gold.

; DrawMenu: hl = list of texts.
DrawMenu:
    ld c, MENU_Y
    ld e, 0                 ; line number
.line
    push hl
    push de
    ; arrow or blank in front
    ld a, [wMenuPick]
    cp e
    ld a, PAL_TEXT
    jr nz, .notPicked
    ld a, PAL_PICK
.notPicked
    ldh [hTextPal], a
    ld b, MENU_X
    ld a, [wMenuPick]
    cp e
    ld a, ' '
    jr nz, .arrow
    ld a, '>'
.arrow
    push bc
    call PutTile
    pop bc
    pop de
    pop hl
    push hl
    push de
    ld a, [hli]             ; this line's text
    ld d, [hl]
    ld e, a
    ld b, MENU_X + 2
    push bc
    call PrintLine
    pop bc
    pop de
    pop hl
    inc hl
    inc hl
    inc c
    inc e
    ld a, [wMenuCount]
    cp e
    jr nz, .line
    ret

; MenuMove: hl = list of texts. Up/down move the arrow and redraw.
MenuMove:
    ldh a, [hDirs]
    ld b, a
    ld a, [wMenuPick]
    bit PADB_UP, b
    jr z, .notUp
    and a
    ret z
    dec a
    jr .moved
.notUp
    bit PADB_DOWN, b
    ret z
    inc a
    ld c, a
    ld a, [wMenuCount]
    cp c
    ret z
    ld a, c
.moved
    ld [wMenuPick], a
    push hl
    ld a, SFX_MENU
    call PlaySfx
    call ClearHelpLine
    pop hl
    jp DrawMenu

ClearHelpLine:
    ld a, PAL_TEXT
    ldh [hTextPal], a
    ld c, 13
    jp ClearLine

; ---------------------------------------------------------------------------
; Texts
TxtTitle:     db "KIP'S PARLOR", STR_END
TxtPickGame:  db "PICK A GAME, PAL!", STR_END
TxtTitleHelp: db "D-PAD MOVE  A PICK", STR_END
TxtCopyright: db "KETTLE FORGE 2026", STR_END
TxtCheckers:: db "CHECKERS", STR_END
TxtKipAsks:   db "WHO'S PLAYING?", STR_END
TxtModeHelp:  db "A START   B BACK", STR_END
TxtWaiting:   db "WAITING FOR YOUR", STR_END
TxtHosting:   db "PARTNER TO JOIN...", STR_END
TxtJoining:   db "PARTNER TO HOST...", STR_END
TxtCancel:    db "B CANCEL", STR_END
TxtWrongGame: db "DIFFERENT GAME!", STR_END

GameNames:
    dw TxtCheckers, TxtReversi, TxtDots, TxtFour
TxtReversi:   db "REVERSI", STR_END
TxtDots:      db "DOTS AND BOXES", STR_END
TxtFour:      db "FOUR IN A ROW", STR_END

ModeNames:
    dw TxtVsKip, Txt2P, TxtHost, TxtJoin
TxtVsKip:     db "VS KIP", STR_END
Txt2P:        db "2 PLAYERS", STR_END
TxtHost:      db "LINK: HOST", STR_END
TxtJoin:      db "LINK: JOIN", STR_END
