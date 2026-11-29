; GBC hardware registers used by Kip's Parlor.
; Written from public documentation (Pan Docs), with plain-English names.
IF !DEF(HARDWARE_INC)
DEF HARDWARE_INC EQU 1

DEF rP1    EQU $FF00 ; joypad: pick the D-pad or the buttons, then read them
DEF rSB    EQU $FF01 ; link port: the byte to send / the byte just received
DEF rSC    EQU $FF02 ; link port control: bit 7 = transfer running, bit 0 = we drive the clock
DEF rDIV   EQU $FF04 ; divider: counts up all the time (used to stir the random numbers)
DEF rIF    EQU $FF0F ; which interrupts are waiting
DEF rNR10  EQU $FF10 ; sound channel 1: pitch sweep
DEF rNR11  EQU $FF11 ; sound channel 1: duty (wave shape) and length
DEF rNR12  EQU $FF12 ; sound channel 1: volume envelope
DEF rNR13  EQU $FF13 ; sound channel 1: pitch, low 8 bits
DEF rNR14  EQU $FF14 ; sound channel 1: pitch, high 3 bits + bit 7 = start the note
DEF rNR21  EQU $FF16 ; sound channel 2: duty and length
DEF rNR22  EQU $FF17 ; sound channel 2: volume envelope
DEF rNR23  EQU $FF18 ; sound channel 2: pitch, low 8 bits
DEF rNR24  EQU $FF19 ; sound channel 2: pitch, high 3 bits + start
DEF rNR41  EQU $FF20 ; noise channel: length
DEF rNR42  EQU $FF21 ; noise channel: volume envelope
DEF rNR43  EQU $FF22 ; noise channel: "pitch" and texture
DEF rNR44  EQU $FF23 ; noise channel: bit 7 = start
DEF rNR50  EQU $FF24 ; master volume
DEF rNR51  EQU $FF25 ; which channels play on the left / right speaker
DEF rNR52  EQU $FF26 ; sound on/off
DEF rLCDC  EQU $FF40 ; screen control (on/off, which layers are shown)
DEF rSCY   EQU $FF42 ; background scroll Y
DEF rSCX   EQU $FF43 ; background scroll X
DEF rLY    EQU $FF44 ; the screen line being drawn right now (0-153; 144+ = VBlank)
DEF rDMA   EQU $FF46 ; starts the fast copy of the sprite table (OAM DMA)
DEF rVBK   EQU $FF4F ; GBC: which video memory bank the CPU sees (0 = tiles/map, 1 = attributes)
DEF rHDMA1 EQU $FF51 ; GBC video DMA: source address, high byte
DEF rHDMA2 EQU $FF52 ; GBC video DMA: source address, low byte (low 4 bits ignored)
DEF rHDMA3 EQU $FF53 ; GBC video DMA: destination in video memory, high byte
DEF rHDMA4 EQU $FF54 ; GBC video DMA: destination, low byte (low 4 bits ignored)
DEF rHDMA5 EQU $FF55 ; GBC video DMA: length/16 - 1; bit 7 clear = copy everything now
DEF rBCPS  EQU $FF68 ; GBC background palette: which colour to write (bit 7 = step after write)
DEF rBCPD  EQU $FF69 ; GBC background palette: colour data
DEF rOCPS  EQU $FF6A ; GBC sprite palette: which colour to write
DEF rOCPD  EQU $FF6B ; GBC sprite palette: colour data
DEF rIE    EQU $FFFF ; which interrupts are allowed

DEF IEF_VBLANK EQU %00000001 ; the "screen finished drawing" interrupt
DEF IEF_SERIAL EQU %00001000 ; the "link port finished a byte" interrupt

; Screen control bits
DEF LCDCF_ON    EQU %10000000 ; screen on
DEF LCDCF_BLK01 EQU %00010000 ; background tiles live at $8000 (shared with sprites)
DEF LCDCF_OBJON EQU %00000010 ; sprites on
DEF LCDCF_BGON  EQU %00000001 ; background on (on GBC: background has priority control)

; Sprite flag bits (4th byte of each sprite). On GBC the low 3 bits pick the palette.
DEF OAMF_XFLIP  EQU %00100000 ; mirror left-right
DEF OAMF_YFLIP  EQU %01000000 ; mirror up-down

; Joypad bits after ReadPad (1 = pressed). Low half = D-pad, high half = buttons.
DEF PADB_RIGHT  EQU 0
DEF PADB_LEFT   EQU 1
DEF PADB_UP     EQU 2
DEF PADB_DOWN   EQU 3
DEF PADB_A      EQU 4
DEF PADB_B      EQU 5
DEF PADB_SELECT EQU 6
DEF PADB_START  EQU 7
DEF PADF_RIGHT  EQU 1 << PADB_RIGHT
DEF PADF_LEFT   EQU 1 << PADB_LEFT
DEF PADF_UP     EQU 1 << PADB_UP
DEF PADF_DOWN   EQU 1 << PADB_DOWN
DEF PADF_A      EQU 1 << PADB_A
DEF PADF_B      EQU 1 << PADB_B
DEF PADF_SELECT EQU 1 << PADB_SELECT
DEF PADF_START  EQU 1 << PADB_START

; A GBC colour: red, green, blue, each 0-31.
MACRO rgb
    dw (\1) | (\2) << 5 | (\3) << 10
ENDM

ENDC
