; Kettle Link: the shared message format for two-player Kettle Classics on GBC/GB.
; See shared/link/LINK.md for the full description. Include this from any game
; that uses shared/link/link.asm.
IF !DEF(LINK_INC)
DEF LINK_INC EQU 1

DEF LINK_VERSION EQU 1   ; bump if the message format ever changes

; Every message on the wire is 6 bytes: SYNC, TYPE, SEQ, A, B, CHECK.
DEF LINK_SYNC  EQU $4B   ; first byte of every message
DEF LINK_IDLE  EQU $00   ; sent between messages when there is nothing to say
DEF LINK_MIX   EQU $5A   ; CHECK = (TYPE + SEQ + A + B) xor LINK_MIX

; Message types
DEF LT_HELLO   EQU $01   ; A = game id, B = LINK_VERSION. Sent until the partner answers.
DEF LT_MOVE    EQU $02   ; A, B = the move (each game decides what they mean)
DEF LT_ACK     EQU $03   ; SEQ = the message being confirmed. Never itself confirmed.
DEF LT_QUIT    EQU $04   ; the player left the game
DEF LT_REMATCH EQU $05   ; the player wants another game (reserved)

; Game ids (byte A of HELLO). Both sides must be playing the same game.
DEF GAME_CHECKERS   EQU 1
DEF GAME_REVERSI    EQU 2
DEF GAME_DOTS       EQU 3
DEF GAME_FOUR       EQU 4

; Roles
DEF LINK_OFF   EQU 0
DEF LINK_HOST  EQU 1     ; drives the link clock, plays first
DEF LINK_GUEST EQU 2     ; follows the host's clock

ENDC
