; =============================================================================
; save.asm: keeps the best score on the cartridge, so it survives power-off.
;
; The cartridge header (main.asm) says this cart has a small battery-backed RAM
; chip (8 KB, at $A000-$BFFF) and an MBC1 chip that switches it on and off.
; On a real cart a coin battery keeps that RAM alive; emulators and Kernelcade
; keep it in a .sav file next to the ROM.
;
; The RAM is switched OFF except for the moment we read or write it. Writing
; $0A anywhere in $0000-$1FFF switches it on; writing $00 switches it off. If
; the power goes while it's on, the data can get scrambled, so we keep that
; moment short.
;
; What we store (7 bytes):
;   "KDHS"      4 letters that say "this is Kernel Drop's save", so a blank or
;               scrambled chip (random bytes) isn't mistaken for a score
;   score       2 bytes, the same format as wHiScore
;   check       a check byte made from the score; if it doesn't match, the
;               score is thrown away and the best score starts at 0 again
; =============================================================================

DEF RAM_ENABLE  EQU $0000   ; write $0A here to switch the save RAM on
DEF RAM_ON      EQU $0A
DEF RAM_OFF     EQU $00
DEF CHECK_SALT  EQU $A5     ; mixed into the check byte, so all-zero RAM fails

SECTION "Save data", SRAM[$A000]
sMagic:     ds 4
sHiScore:   ds 2
sCheck:     ds 1

SECTION "Save code", ROM0

; LoadHiScore: at power-on, copy the saved best score into wHiScore.
; If there is no good save, wHiScore is left as it is (0).
LoadHiScore::
    ld a, RAM_ON
    ld [RAM_ENABLE], a
    ; Do the 4 letters match?
    ld hl, sMagic
    ld de, SaveMagic
    ld c, 4
.magic
    ld a, [de]
    cp [hl]
    jr nz, .done            ; no: blank or someone else's data
    inc de
    inc hl
    dec c
    jr nz, .magic
    ; hl now points at sHiScore. Check the check byte.
    ld a, [hli]
    ld e, a                 ; e = low byte
    ld a, [hli]
    ld d, a                 ; d = high byte
    call MakeCheck          ; a = what the check byte should be
    cp [hl]
    jr nz, .done            ; scrambled: forget it
    ld a, e
    ld [wHiScore], a
    ld a, d
    ld [wHiScore + 1], a
.done
    ld a, RAM_OFF
    ld [RAM_ENABLE], a
    ret

; SaveHiScore: write wHiScore to the cartridge.
SaveHiScore::
    ld a, RAM_ON
    ld [RAM_ENABLE], a
    ld hl, sMagic
    ld de, SaveMagic
    ld c, 4
.magic
    ld a, [de]
    ld [hli], a
    inc de
    dec c
    jr nz, .magic
    ld a, [wHiScore]
    ld e, a
    ld [hli], a
    ld a, [wHiScore + 1]
    ld d, a
    ld [hli], a
    call MakeCheck
    ld [hl], a
    ld a, RAM_OFF
    ld [RAM_ENABLE], a
    ret

; MakeCheck: a = check byte for the score in de (e = low, d = high).
; Adds the two bytes, then flips some bits with CHECK_SALT.
MakeCheck:
    ld a, e
    add a, d
    xor CHECK_SALT
    ret

SaveMagic:
    db "KDHS"
