; Shared constants for Kip's Parlor.
IF !DEF(GAME_INC)
DEF GAME_INC EQU 1

DEF MAP_BYTES EQU 32 * 18   ; the part of the background map we use (18 rows of 32)

; Screens
DEF STATE_TITLE    EQU 0    ; pick a game
DEF STATE_MODE     EQU 1    ; pick vs Kip / 2 players / link
DEF STATE_LINKWAIT EQU 2    ; waiting for the link partner
DEF STATE_CHECKERS EQU 3    ; the four games, in menu order (STATE_CHECKERS + wGamePick)
DEF STATE_REVERSI  EQU 4
DEF STATE_DOTS     EQU 5
DEF STATE_FOUR     EQU 6
DEF STATE_SPLASH   EQU 7    ; the title picture with PRESS START (first screen)

; How the game is being played
DEF MODE_KIP   EQU 0        ; you against Kip (the computer)
DEF MODE_2P    EQU 1        ; two players taking turns on one device
DEF MODE_HOST  EQU 2        ; link play, this side hosts (plays Red, moves first)
DEF MODE_JOIN  EQU 3        ; link play, this side joins (plays Gold)
DEF MODE_LAB   EQU 4        ; Lab (hidden test mode): Kip plays both sides, over and over

; Background palettes (attribute bits 0-2)
DEF PAL_TEXT      EQU 0     ; cream text on dark brown
DEF PAL_LIGHT     EQU 1     ; light board square
DEF PAL_RED       EQU 2     ; dark square, red piece colours
DEF PAL_GOLD      EQU 3     ; dark square, gold piece colours
DEF PAL_RED_HI    EQU 4     ; highlighted square, red piece colours
DEF PAL_GOLD_HI   EQU 5     ; highlighted square, gold piece colours
DEF PAL_KIP       EQU 6     ; Kip's colours
DEF PAL_PICK      EQU 7     ; gold text: the menu line that's picked

; Sprite palettes (sprite attribute bits 0-2)
DEF OBJ_CURSOR    EQU 0     ; the corner brackets
DEF OBJ_RED       EQU 2     ; a red disc on the move (Four in a row's falling disc)
DEF OBJ_GOLD      EQU 3     ; a gold disc on the move

; Sound effects (PlaySfx)
DEF SFX_MOVE    EQU 0
DEF SFX_SELECT  EQU 1
DEF SFX_CAPTURE EQU 2
DEF SFX_KING    EQU 3
DEF SFX_BAD     EQU 4
DEF SFX_MENU    EQU 5

ENDC
