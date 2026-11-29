; Sound for Kip's Parlor: short effects on channel 1, little tunes on channel 2.

INCLUDE "hardware.inc"
INCLUDE "game.inc"

SECTION "Sound vars", WRAM0
wTunePtr:   dw   ; next note of the tune playing (0 = none)
wTuneTimer: db   ; frames left on the current note

SECTION "Sound", ROM0

SoundInit::
    ld a, $80               ; sound on
    ldh [rNR52], a
    ld a, $77               ; full volume left and right
    ldh [rNR50], a
    ld a, $FF               ; every channel to both speakers
    ldh [rNR51], a
    xor a
    ld [wTunePtr], a
    ld [wTunePtr + 1], a
    ld [wTuneTimer], a
    ret

; PlaySfx: a = SFX_* number. Each effect is 5 bytes: the values for NR10-NR14.
PlaySfx::
    ld b, a
    add a
    add a
    add b                   ; * 5
    ld hl, SfxTable
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ld a, [hli]
    ldh [rNR10], a
    ld a, [hli]
    ldh [rNR11], a
    ld a, [hli]
    ldh [rNR12], a
    ld a, [hli]
    ldh [rNR13], a
    ld a, [hl]
    ldh [rNR14], a
    ret

SfxTable:
    ;   sweep, duty,  volume, pitch lo, pitch hi + start
    db $00,   $80,   $81,    $D6,      $86     ; MOVE: a soft click (pitch 1750)
    db $00,   $80,   $A1,    $30,      $87     ; SELECT: higher tick (1840)
    db $2B,   $80,   $C2,    $DC,      $85     ; CAPTURE: a falling chirp (1500)
    db $15,   $80,   $F3,    $A4,      $86     ; KING: a rising chime (1700)
    db $00,   $40,   $B1,    $B0,      $84     ; BAD: a low buzz (1200)
    db $00,   $80,   $71,    $6C,      $87     ; MENU: a quiet blip (1900)

; PlayTune: hl = tune (notes of: pitch word, frames byte; ends with pitch 0).
PlayTune::
    ld a, l
    ld [wTunePtr], a
    ld a, h
    ld [wTunePtr + 1], a
    ld a, 1                 ; start the first note on the next tick
    ld [wTuneTimer], a
    ret

; PlayPop: the POP jingle, starting with a noise "pop".
PlayPop::
    xor a
    ldh [rNR41], a
    ld a, $F1
    ldh [rNR42], a
    ld a, $45
    ldh [rNR43], a
    ld a, $80
    ldh [rNR44], a
    ld hl, TunePop
    jr PlayTune

PlayKipMotif::
    ld hl, TuneKip
    jr PlayTune

; SoundTick: once per frame. Moves the tune along.
SoundTick::
    ld hl, wTuneTimer
    ld a, [hl]
    and a
    ret z
    dec [hl]
    ret nz
    ; next note
    ld a, [wTunePtr]
    ld l, a
    ld a, [wTunePtr + 1]
    ld h, a
    ld a, [hli]
    ld e, a                 ; pitch low
    ld a, [hli]
    ld d, a                 ; pitch high
    or e
    jr z, .end
    ld a, [hli]
    ld [wTuneTimer], a
    ld a, l
    ld [wTunePtr], a
    ld a, h
    ld [wTunePtr + 1], a
    ld a, $80               ; duty 50%
    ldh [rNR21], a
    ld a, $C3               ; loud, fading
    ldh [rNR22], a
    ld a, e
    ldh [rNR23], a
    ld a, d
    or $80                  ; start the note
    ldh [rNR24], a
    ret
.end
    xor a
    ld [wTuneTimer], a
    ret

; Kip's motif (shared/sound/KIP_MOTIF.md): G5 C6 E6 D6 G6.
; Pitch value = 2048 - 131072 / frequency.
TuneKip:
    dw 1881
    db 5
    dw 1923
    db 5
    dw 1949
    db 5
    dw 1936
    db 5
    dw 1964
    db 14
    dw 0
; POP jingle: C6 E6 G6 C7.
TunePop:
    dw 1923
    db 4
    dw 1949
    db 4
    dw 1964
    db 4
    dw 1985
    db 18
    dw 0
