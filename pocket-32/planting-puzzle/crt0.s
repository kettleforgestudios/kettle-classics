@ Planting Puzzle: the first code the Pocket 32 runs.
@
@ The cartridge header sits at the very start of the ROM. Its first word is a jump
@ over the rest of the header to "start" below. The logo area stays empty (all zeros):
@ Kernelcade and most emulators don't need it, and it isn't ours to copy.
@ header.py fills in the title, code and checksum after linking.

    .section .header, "ax"
    .arm
    .global _start
_start:
    b       start                   @ jump over the header
    .space  156                     @ logo area: left empty on purpose
    .ascii  "PLANTPUZZLE "          @ title, 12 characters (header.py rewrites it)
    .ascii  "KPPE"                  @ game code
    .ascii  "KF"                    @ maker code
    .byte   0x96                    @ fixed value every Pocket 32 header has
    .byte   0, 0                    @ unit code, device type
    .space  7                       @ reserved
    .byte   0                       @ version
    .byte   0                       @ header checksum (header.py works it out)
    .space  2                       @ reserved

    .text
    .arm
start:
    @ Switch to "system" mode with interrupts off and give it a stack near the top of
    @ the fast work RAM (IWRAM). We never turn interrupts on: the game waits for the
    @ blank between frames by watching the line counter instead.
    mov     r0, #0xDF
    msr     cpsr_c, r0
    ldr     sp, =0x03007F00

    @ Copy starting values of variables from ROM into work RAM (.data) ...
    ldr     r0, =__data_lma
    ldr     r1, =__data_start
    ldr     r2, =__data_end
1:  cmp     r1, r2
    ldrlo   r3, [r0], #4
    strlo   r3, [r1], #4
    blo     1b

    @ ... and set every other variable to zero (.bss).
    ldr     r1, =__bss_start
    ldr     r2, =__bss_end
    mov     r3, #0
2:  cmp     r1, r2
    strlo   r3, [r1], #4
    blo     2b

    @ Jump to main() in main.c. It is compiled as Thumb code (small 16-bit
    @ instructions, faster from the cartridge), and "bx" switches modes for us.
    ldr     r0, =main
    mov     lr, pc
    bx      r0
3:  b       3b                      @ main never returns, but just in case
