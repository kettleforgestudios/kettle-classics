; Shared turn rules for the parlor games that use parlor.asm (Reversi, Dots and
; boxes, Four in a row). Checkers keeps its own copy, written first.
IF !DEF(PARLOR_INC)
DEF PARLOR_INC EQU 1

; The two sides. Red always moves first.
DEF RED   EQU 1
DEF GOLD  EQU 2

; Who moves a side (PController)
DEF CTRL_HUMAN  EQU 0
DEF CTRL_KIP    EQU 1
DEF CTRL_REMOTE EQU 2

; What's happening now (wPPhase). Each game's update has a table in this order.
DEF PH_HUMAN  EQU 0   ; waiting for a player on this device
DEF PH_KIP    EQU 1   ; Kip is thinking
DEF PH_REMOTE EQU 2   ; waiting for the link partner's move
DEF PH_OVER   EQU 3   ; game over
DEF PH_PAUSE  EQU 4   ; pause menu
DEF PH_WAIT   EQU 5   ; a short pause the game uses itself (Reversi: "no move, pass"; Four in a row: a disc falling)

DEF KIP_DELAY  EQU 40 ; frames Kip "thinks" before a move, so you can follow it
DEF LAB_DELAY  EQU 2  ; ...and in the Lab, where speed matters more
DEF LAB_REST   EQU 90 ; frames the Lab shows a result before the next game

ENDC
