; =============================================================================
; Kernel Drop - Chapter 1 of Kettle Classics (Pocket / Game Boy)
; (c) 2026 Kettle Forge Studios. Original code, art and sound.
;
; Steer a rain cloud and water a plant so it grows up, up, up. Every drop
; that hits the growing tip (the bud) helps it grow; now and then it wanders
; left or right, so you have to move the cloud to follow it, and the screen
; scrolls up as it climbs. Bugs fly in and chew the stem: splash them away, or
; everything above the bite falls off and is lost. Story mode has six stages
; that add the sun, wind and bugs, and ends with Kip (our kernel) on top of his
; own corn stalk. Endless mode keeps going for a high score. A hidden Lab mode
; tests the hardware.
;
; The game is split into files that are all pulled into this one with INCLUDE
; (so they share every name and constant):
;   main.asm   start-up, memory map, main loop, screen jobs, helpers, texts
;   title.asm  title screen with the mode menu, and the ending
;   play.asm   the game itself: stages, cloud, rain, the plant, bugs, twists
;   sound.asm  sound effects, short tunes and the background music player
;   lab.asm    the hidden Lab mode (button, sound, sprite/layer, timer tests)
;
; Real Game Boy rules we follow:
;   - Video memory is only changed while the screen is off, or during VBlank
;     (the short break between frames). Each VBlank job first checks that
;     enough of the break is left; if not, it simply waits for the next frame.
;   - Sprites are moved with OAM DMA from a copy in work RAM.
;   - No more than 10 sprites on one screen line: bugs fly below the cloud,
;     so cloud + bug never share a line (drops 8 + one bug 2 = 10).
;   - The wave channel is switched off before its wave memory is written or a
;     new note is started (the original handheld can scramble it otherwise).
; =============================================================================

INCLUDE "hardware.inc"
INCLUDE "charmap.inc"
INCLUDE "notes.inc"

; --- Title screen -------------------------------------------------------------
DEF KIP_X       EQU 72     ; Kip's position on the title screen (pixels)
DEF KIP_Y       EQU 64
DEF HOP_HEIGHT  EQU 12     ; how many pixels a hop lifts Kip
DEF MENU_ROW    EQU 11     ; "STORY" is on this row, "ENDLESS" on the next
DEF MENU_COL    EQU 6      ; column of the menu arrow

; --- Play screen --------------------------------------------------------------
; The play screen scrolls up as the plant grows. The background map is 32 rows
; tall, but the world is 64 rows tall, so the map is used like a ring: world
; row r is drawn on map row r % 32, just before it scrolls into view.
; The window layer (which never scrolls) is a panel at the bottom: one row for
; the score bar, and two message rows that slide into view when needed.
DEF CLOUD_MIN_X EQU 0      ; cloud can move from the left edge...
DEF CLOUD_MAX_X EQU 136    ; ...to the right edge (screen 160 - cloud 24)
DEF CLOUD_TOP   EQU 8      ; highest the cloud can go
DEF CLOUD_LOW   EQU 40     ; lowest the cloud can go
DEF CLOUD_START_X EQU 60   ; starts right over the seed (column 9)
DEF CLOUD_START_Y EQU 24
DEF PANEL_SHUT  EQU 136    ; window top when only the score bar shows
DEF PANEL_OPEN  EQU 120    ; window top when the two message rows show too
DEF MAX_DROPS   EQU 8      ; up to 8 drops in the air at once
; Drops fall with a little gravity: they start slowly and speed up, which looks
; smoother than a fixed speed. Speeds are in 1/16ths of a pixel per frame.
DEF DROP_START    EQU 16   ; 1 pixel per frame when a drop leaves the cloud
DEF DROP_GRAVITY  EQU 1    ; +1/16 pixel per frame, every frame
DEF DROP_TOP      EQU 64   ; never faster than 4 pixels per frame
DEF A_DELAY     EQU 8      ; frames between single drops (A)
DEF POUR_EVERY  EQU 4      ; while pouring (B), one drop every 4 frames
DEF POUR_LIMIT  EQU 48     ; pour this many frames in a row...
DEF TIRED_TIME  EQU 90     ; ...and the cloud rests this long (1.5 seconds)
DEF INTRO_TIME  EQU 120    ; the stage name shows for 2 seconds before play

; --- The world and the plant ------------------------------------------------------
DEF WORLD_COLS  EQU 20     ; as wide as the screen (it never scrolls sideways)
DEF WORLD_ROWS  EQU 64     ; 64 rows = 512 pixels tall
DEF GROUND_ROW  EQU 62     ; rows 62-63 are soil
DEF ROOT_COL    EQU 9      ; the seed is planted in column 9, just above the soil
DEF ROOT_ROW    EQU GROUND_ROW - 1
DEF CAM_MAX     EQU WORLD_ROWS * 8 - PANEL_SHUT  ; camera at the very bottom
DEF MAX_CELLS   EQU 250    ; most pieces of plant at once (255 = "none", so less)
DEF CELL_SIZE   EQU 4      ; bytes per piece in wCells (see C_xxx)
DEF MAX_TIPS    EQU 4      ; most growing tips at once
DEF TIP_SIZE    EQU 8      ; bytes per tip in wTips (see T_xxx)
DEF MAX_BUGS    EQU 2
DEF BUG_SIZE    EQU 8      ; bytes per bug in wBugs (see B_xxx)
DEF MAX_PIECES  EQU 4      ; falling bits of plant shown after a bite
DEF WATER_MAX   EQU 63     ; a tip holds 0-63 water
DEF DROP_WATER  EQU 4      ; each drop that hits a tip adds this much
DEF GROW_AT     EQU 32     ; with this much water a tip grows one piece...
DEF GROW_COST   EQU 24     ; ...and uses up this much of it
DEF START_WATER EQU 24     ; a new bud (the seed, or a stump after a bite) starts with this
DEF THIRSTY_AT  EQU 1      ; a bud with no water left droops (about to wilt)
DEF WILT_TIME   EQU 240    ; frames with no water at all before a tip wilts (4 s)

; One piece of plant ("cell"): where it is, which piece it grew from, and
; which of its edges join other pieces (PLANT_xxx bits). Pieces are kept in
; the order they grew, so a piece's parent always comes before it.
DEF C_COL    EQU 0
DEF C_ROW    EQU 1
DEF C_PARENT EQU 2         ; $FF for the very first piece (the seed)
DEF C_JOINS  EQU 3
DEF PLANT_UP    EQU 1      ; joins (same bits as the stem tiles in make_gfx.py)
DEF PLANT_DOWN  EQU 2
DEF PLANT_LEFT  EQU 4
DEF PLANT_RIGHT EQU 8

; One growing tip
DEF T_STATE  EQU 0         ; TIP_xxx
DEF T_CELL   EQU 1         ; which piece is the bud
DEF T_WATER  EQU 2
DEF T_DRY    EQU 3         ; frames spent with no water
DEF T_SIDE   EQU 4         ; wandering sideways: PLANT_LEFT or PLANT_RIGHT
DEF T_STEPS  EQU 5         ; sideways pieces still to grow
DEF T_SINCE  EQU 6         ; (spare)
DEF T_LOOK   EQU 7         ; how the bud is drawn now (0 fine, 1 thirsty, 2 wilted)
DEF TIP_NONE    EQU 0
DEF TIP_GROWING EQU 1
DEF TIP_WILTED  EQU 2

; One bug
DEF B_STATE  EQU 0         ; BUG_xxx
DEF B_X      EQU 1         ; left edge (pixels)
DEF B_ROW    EQU 2         ; world row it flies along
DEF B_CELL   EQU 3         ; the piece of stem it wants
DEF B_TIMER  EQU 4         ; steps until it comes / until it bites through
DEF B_DIR    EQU 5         ; 0 = facing right, 1 = facing left
DEF B_FALL   EQU 6         ; pixels fallen after being splashed
DEF B_GOALX  EQU 7         ; x where it stops to chew
DEF BUG_AWAY  EQU 0        ; not on screen, waiting
DEF BUG_FLY   EQU 1        ; flying in to its piece of stem
DEF BUG_CHEW  EQU 2        ; chewing: bites through when the timer runs out
DEF BUG_LEAVE EQU 3        ; flying away after a bite
DEF BUG_FALL  EQU 4        ; splashed: tumbling down off the screen
DEF CHEW_TIME EQU 90       ; steps of chewing before the stem breaks (3 s)
DEF BUG_WAIT  EQU 150      ; steps between bugs (5 s or more)
DEF BUG_RIGHT_X EQU 152    ; bugs come in / leave at x = 0 or this

; --- Twists (one bit each in wStageFlags) ---------------------------------------
DEF TWISTB_SUN     EQU 0   ; the sun comes and goes; tips dry twice as fast
DEF TWISTB_WIND    EQU 1   ; drops drift sideways
DEF TWISTB_BUGS    EQU 2   ; bugs fly in and chew the stem; splash them away
DEF TWISTB_SWARM   EQU 3   ; two bugs at once instead of one
DEF SUN_TIME    EQU 150    ; sun changes every 150 steps (every other frame: 5 s)
DEF WIND_TIME   EQU 120    ; wind may turn every 120 steps (4 s)

; --- Modes and stages -------------------------------------------------------------
DEF MODE_STORY   EQU 0
DEF MODE_ENDLESS EQU 1
DEF STORY_STAGES EQU 6
DEF STAGE_SIZE   EQU 9     ; bytes per stage in StoryStages (play.asm)

; --- Sound effects --------------------------------------------------------------
; Each event sets one bit in wSfxQueue or wSfxQueue2. Several can happen in one
; frame; they are all played at the end of the frame (see UpdateSound).
DEF SFXB_START  EQU 0      ; stage starts      (channel 1: rising chirp)
DEF SFXB_PAUSE  EQU 1      ; pause / unpause   (channel 1: blip)
DEF SFXB_TIRED  EQU 2      ; cloud gets tired  (channel 1: falling "phew")
DEF SFXB_WILT   EQU 3      ; a tip wilts       (channel 1: low droop)
DEF SFXB_SPLASH EQU 4      ; drop waters a tip (channel 4: soft noise)
DEF SFXB_FLOOD  EQU 5      ; (Lab sound test)  (channel 4: long splash)
DEF SFXB_SPROUT EQU 6      ; plant wanders     (channel 2: 3-note tune)
DEF SFXB_RESULT EQU 7      ; round over        (channel 2: happy or sad tune)
DEF SFX2B_CAW   EQU 0      ; a bug arrives     (channel 1: buzz)
DEF SFX2B_SCARE EQU 1      ; bug splashed      (channel 4: flutter)
DEF SFX2B_KIP   EQU 2      ; Kip's motif       (channel 2: Kip's "voice")
DEF SFX2B_POP   EQU 3      ; the POP jingle    (channel 4 pop + channel 2)
DEF SFX2B_MENU  EQU 4      ; menu move, and the plant grows (channel 1: tick)
DEF SFX2B_BIG   EQU 5      ; a big clear       (channel 4 rumble + channel 2 fanfare)
DEF SFX2B_SNAP  EQU 6      ; a bug bites through (channel 4: crunch)

; QUEUE_SFX SFXB_xxx / QUEUE_SFX2 SFX2B_xxx: ask for a sound. Keeps every
; register (even a and flags) so it can be dropped into the middle of any routine.
MACRO QUEUE_SFX
    push af
    ld a, [wSfxQueue]
    set \1, a
    ld [wSfxQueue], a
    pop af
ENDM
MACRO QUEUE_SFX2
    push af
    ld a, [wSfxQueue2]
    set \1, a
    ld [wSfxQueue2], a
    pop af
ENDM

; ADD_A_TO_HL: hl = hl + a (a is changed).
MACRO ADD_A_TO_HL
    add a, l
    ld l, a
    adc a, h               ; a = h + l + carry...
    sub l                  ; ...minus l = h + carry
    ld h, a
ENDM

; Game states (which screen we're on)
DEF STATE_TITLE  EQU 0
DEF STATE_PLAY   EQU 1
DEF STATE_ENDING EQU 2
DEF STATE_LAB    EQU 3

; Sprite slots in the sprite table (each slot is 4 bytes)
DEF SLOT_MAIN   EQU 0      ; slots 0-5: Kip (title/ending/Lab) or the cloud (play, 24 wide)
DEF SLOT_DROPS  EQU 6      ; slots 6-13: water drops
DEF SLOT_BUGS   EQU 14     ; slots 14-21: two bugs
DEF SLOT_PIECES EQU 22     ; slots 22-25: falling pieces of plant
DEF SLOT_GAUGES EQU 26     ; slots 26-29: tip view water gauge
DEF SLOT_SUN    EQU 30     ; slots 30-33: the sun (top-right)
DEF SLOT_WIND   EQU 34     ; slots 34-35: wind arrows (top-left)
DEF SLOT_COUNT  EQU 36

; --- Sky shades -------------------------------------------------------------------
; The sky changes as the plant climbs: day near the ground, a pale haze higher
; up, and evening with stars near the top. It's done like many late Game Boy
; games did it: the background shades (rBGP) are switched partway down the
; screen, on the line where a band starts, by the STAT interrupt. The window
; (the bottom panel) gets its own reversed shades: light text on a dark bar.
DEF HAZE_ROW    EQU 44     ; world rows above this one are in the haze
DEF DUSK_ROW    EQU 24     ; ...and above this one it's evening
DEF HORIZON_ROW EQU GROUND_ROW - 8 ; the scenery (silo, barn, tree) fills 8 rows
DEF PAL_DAY  EQU %11100100 ; colour 0 white, 1 light, 2 dark, 3 black
DEF PAL_HAZE EQU %11100001 ; sky (0) light grey, highlights (1) white
DEF PAL_DUSK EQU %11010010 ; sky (0) dark grey, highlights and stars (1) white
DEF PAL_HUD  EQU %00011011 ; reversed: black bar, white letters

; =============================================================================
; Memory we use (work RAM). Fixed addresses so automatic tests can find them
; (the test script looks the names up in kernel-drop.sym).
; =============================================================================
SECTION "Game state", WRAM0[$C000]
wBootMarker::  db  ; $42 once start-up finished (tests check this)
wJoyHeld::     db  ; buttons held right now (bits: see hardware.inc)
wJoyPressed::  db  ; buttons that went down THIS frame
wFrameCount::  db  ; counts up every frame (60 per second)
wHopTimer::    db  ; > 0 while Kip is in the air (title, ending)
wGameState::   db  ; STATE_xxx
wRandom::      dw  ; random number generator state (never 0)

; --- Round variables: all cleared when a stage starts -------------------------
wRoundStart::
wCloudX::      db  ; cloud left edge (pixels)
wCloudY::      db  ; cloud top edge (pixels)
wPaused::      db  ; 1 = paused
wMoistureView::db  ; 1 = tip view: a water gauge beside each growing tip
wDropDelay::   db  ; frames until A can drop again
wPourTimer::   db  ; how long B has been held (while pouring)
wTiredTimer::  db  ; > 0 while the cloud rests after a long pour
wActiveDrops:: db  ; how many drops are in the air (tests read this)
wDrops::       ds MAX_DROPS * 2  ; each drop = Y, X (Y = 0 means unused)
wDropSpeed::   ds MAX_DROPS      ; each drop's falling speed (1/16 pixel per frame)
wDropFrac::    ds MAX_DROPS      ; each drop's leftover 1/16ths of a pixel
wTips::        ds MAX_TIPS * TIP_SIZE
wTipScreen::   ds MAX_TIPS * 2   ; each tip's place on screen this frame: Y, X (Y = 0: off screen)
wBugs::        ds MAX_BUGS * BUG_SIZE
wPieces::      ds MAX_PIECES * 3 ; falling pieces: Y (0 = unused), X, speed
wCellCount::   db  ; how many pieces of plant there are
wTopRow::      db  ; the highest row the plant reaches
wHeight::      db  ; how tall the plant is (in rows; the seed alone is 1)
wTarget::      db  ; how tall it must grow to clear the stage
wGoalRow::     db  ; the world row of the dotted goal line
wEarY::        db  ; Kip's corn on screen (Y = 0: not grown yet)
wEarX::        db
wWanderOdds::  db  ; chance (out of 16) that a piece starts a wander sideways
wWanderLen::   db  ; most extra sideways pieces in one wander (0-3)
wLost::        db  ; pieces lost to bugs this round
wCamY::        dw  ; camera: world pixel at the top of the screen
wCamRow::      db  ; wCamY / 8, to notice when a new row scrolls in
wGroundY::     db  ; the soil's place on screen (or PANEL_SHUT if lower)
wPanelY::      db  ; where the window (bottom panel) starts on screen
wRowJobs::     ds 2 ; world rows to copy to the screen next VBlank ($FF = none)
wGameOver::    db  ; 1 = the round is over (result showing)
wDryTick::     db  ; counts frames until the tips dry a little more
wDryNow::      db  ; 1 = tips lose water this frame
wResult::      db  ; 1 = stage cleared, 0 = not (valid once wGameOver = 1)
wIntroTimer::  db  ; > 0 while the stage name is showing
wSunOut::      db  ; 1 = the sun is out (tips dry twice as fast)
wSunTimer::    db  ; steps until the sun comes out / goes away
wWind::        db  ; 0 = calm, 1 = blowing right, $FF (-1) = blowing left
wWindTimer::   db  ; steps until the wind may turn
wHudWind::     db  ; tile shown for the wind (0 = none)
wTipIndex::    db  ; loop counter used while updating tips
wBugIndex::    db  ; loop counter used while updating bugs
wBugY::        ds MAX_BUGS ; each bug's top on screen this frame (0 = off screen)
wTmpCell::     db  ; scratch: the piece being worked on
wTmpNew::      db  ;   a new piece (or the stump after a bite)
wTmpDir::      db  ;   a direction (PLANT_xxx)
wTmpRow::      db  ;   a spot being tried: row...
wTmpCol::      db  ;   ...and column
wTmpTip::      db  ;   a tip slot
wTmpCount::    db  ;   pieces that fell
wRoundEnd::
; ------------------------------------------------------------------------------

wMsgPtr::      dw  ; text shown on the first message row of the panel
wMsgDirty::    db
wMsg2Ptr::     dw  ; text shown on the second message row
wMsg2Dirty::   db
wMsgBuf::      ds 13 ; room to build a message in RAM (12 letters + end mark)
wHudBuf::      ds 20 ; the score bar, ready to copy
wHudDirty::    db
wMenu::        db  ; title menu: MODE_STORY or MODE_ENDLESS
wMenuDirty::   db
wMode::        db  ; mode being played
wStage::       db  ; stage number, counting from 0
wStageFlags::  db  ; twists in this stage (TWISTB_xxx bits)
wStageDry::    db  ; frames between dryings in this stage
wKipStage::    db  ; 1 = Kip's stage: the top of the stalk becomes Kip's corn
wScore::       dw  ; score / 10, as 4 decimal digits (BCD: low byte first)
wHiScore::     dw  ; best score ever: kept on the cartridge (see save.asm)
wShake::       db  ; frames of screen shake left (0 = still)
wSfxQueue::    db  ; sounds asked for this frame (one bit each)
wSfxQueue2::   db
wTunePtr::     dw  ; next note of the tune playing on channel 2
wTuneTimer::   db  ; frames left on the current note (0 = no tune)
wMusicPtr::    dw  ; next note of the music on channel 3
wMusicLoop::   dw  ; where the music starts again when it reaches the end
wMusicTimer::  db  ; frames left on the current music note (0 = no music)
wLabPage::     db  ; Lab mode page (0-3)
wLabSel::      db  ; sound test: chosen channel (0-3)
wLabWindow::   db  ; layer test: 1 = window layer on
wLabKipX::     db  ; sprite test: Kip's position
wLabKipY::     db
wLabFrames::   dw  ; timer test: frames since the Lab opened
wLabSeconds::  dw  ; ...and seconds (BCD)
wLabTick::     db  ; frames toward the next second
wLabLines::    ds 40 ; two 20-tile rows the Lab pages draw into
wLabDirty::    db
wVBlankDone::  db  ; set by the VBlank interrupt: a new frame has started
wSplitIdx::    db  ; next entry of wSplits for the STAT interrupt
wSplits::      ds 8 ; shade changes this frame: shades, next line, shades, ... $FF
wNextTop::     db  ; next frame's shades at the top of the screen...
wNextLine::    db  ; ...the line of its first change ($FF = none)...
wNextSplits::  ds 8 ; ...and its list (copied into wSplits at VBlank)
wStateEnd::

    ; Tips and bugs are stepped through with "inc l", which never carries into
    ; h, so each table must sit inside one 256-byte page.
    ASSERT HIGH(wTips) == HIGH(wTips + MAX_TIPS * TIP_SIZE - 1)
    ASSERT HIGH(wBugs) == HIGH(wBugs + MAX_BUGS * BUG_SIZE - 1)
    ASSERT HIGH(wSplits) == HIGH(wSplits + 7)

; The plant: a map of the whole world (which tile is in each spot) and the
; list of pieces. Also cleared when a stage starts.
SECTION "Plant", WRAMX[$D000]
wGrid::        ds WORLD_ROWS * WORLD_COLS  ; tile in each spot, row by row
wRowDirty::    ds WORLD_ROWS  ; 1 = this world row changed and must be redrawn
wCells::       ds MAX_CELLS * CELL_SIZE
wPlantEnd::
wGone::        ds MAX_CELLS   ; scratch space for a bite (see CutPlant)

; A copy of the sprite table. We edit it any time; the VBlank interrupt copies
; it into the real sprite table with OAM DMA. DMA needs a 256-byte boundary.
SECTION "Shadow OAM", WRAM0, ALIGN[8]
ShadowOAM::    ds 4 * 40  ; 40 sprites x 4 bytes (Y, X, tile, flags)

; High RAM: the only memory the CPU can use while OAM DMA runs.
SECTION "OAM DMA code", HRAM
hOAMDMA::      ds 10      ; size of OAMDMARoutine (checked below)

; =============================================================================
; Cartridge header. rgbfix fills in the title and checksums when we build.
; No Nintendo logo on purpose: Kernelcade doesn't need it.
; =============================================================================
SECTION "Header", ROM0[$100]
    nop
    jp Start
    ds $147 - @, 0
    ; Cartridge type and save RAM size. We set these here, not with rgbfix,
    ; so the build keeps using only "rgbfix -f hg" (title and checksums).
    db $03                  ; $147: MBC1 + RAM + BATTERY (keeps the high score)
    db $00                  ; $148: ROM size 32 KB
    db $02                  ; $149: save RAM size 8 KB
    ds $150 - @, 0

; The VBlank interrupt: runs once per frame, right after the screen is drawn.
SECTION "VBlank interrupt", ROM0[$40]
    jp VBlankHandler

; The STAT interrupt: we only use its "line compare" (rLY = rLYC), to switch
; the background shades partway down the screen (see SetupShades).
SECTION "STAT interrupt", ROM0[$48]
    jp StatHandler

; =============================================================================
; Start-up
; =============================================================================
SECTION "Main", ROM0

Start:
    di                      ; no interrupts while we set things up
    ld sp, $E000            ; stack at the top of work RAM

    ; Sound on: master volume full, every channel to both speakers.
    ld a, $80
    ldh [rNR52], a          ; bit 7 = sound hardware on (must be first)
    ld a, $77
    ldh [rNR50], a          ; left and right volume 7 (the max)
    ld a, $FF
    ldh [rNR51], a
    call LoadWave           ; the wave channel's sound shape (sound.asm)

    call ScreenOff

    ; Copy all our tile pictures into video memory.
    ld hl, VRAM_TILES
    ld de, Tiles
    ld bc, TilesEnd - Tiles
    call MemCopy

    ; Clear all game variables.
    ld hl, wBootMarker
    ld bc, wStateEnd - wBootMarker
    xor a
    call MemFill
    call LoadHiScore        ; best score from the cartridge (save.asm)
    ld a, $5A               ; any starting value except 0
    ld [wRandom], a
    ld a, $C3
    ld [wRandom + 1], a

    ; Clear our sprite table copy, then copy the DMA routine into high RAM.
    call ClearSprites
    ld hl, hOAMDMA
    ld de, OAMDMARoutine
    ld bc, OAMDMARoutineEnd - OAMDMARoutine
    call MemCopy

    ; Shades: colour 0 = lightest ... colour 3 = darkest.
    ld a, %11100100
    ldh [rBGP], a
    ldh [rOBP0], a
    ld a, %01010000         ; pale palette for the tired cloud
    ldh [rOBP1], a
    xor a
    ldh [rSCX], a
    ldh [rSCY], a
    ld a, 7                 ; window layer (the Lab, and the play screen's panel): left edge,
    ldh [rWX], a
    ld a, 128               ; near the bottom of the screen
    ldh [rWY], a

    ld a, $FF
    ldh [rLYC], a           ; no line compare yet (rLY never reaches 255)
    ld a, STATF_LYC
    ldh [rSTAT], a
    ld a, IEF_VBLANK | IEF_STAT
    ldh [rIE], a
    xor a
    ldh [rIF], a
    call EnterTitle         ; draws the title and turns the screen on

    ld a, $42
    ld [wBootMarker], a     ; start-up finished (for automatic tests)
    ei

; =============================================================================
; Main loop. Runs once per frame.
; First: quick video memory jobs (we just woke up in VBlank, so it's safe).
; Then:  read buttons, update the current screen, play sounds.
; =============================================================================
MainLoop:
    halt                    ; sleep until an interrupt...
    ld a, [wVBlankDone]
    and a
    jr z, MainLoop          ; ...a shade change (STAT) doesn't count: sleep again
    xor a
    ld [wVBlankDone], a
    call VBlankJobs
    call ReadJoypad
    call NextRandom         ; stir the random numbers every frame

    ; Jump to the update routine for the current screen (StateTable below).
    ld a, [wGameState]
    add a, a                ; 2 bytes per table entry
    ld hl, StateTable
    ADD_A_TO_HL
    ld a, [hli]
    ld h, [hl]
    ld l, a
    call CallHL

    call SetupShades        ; next frame's sky shades (VBlank puts them in)
    call UpdateSound
    jr MainLoop

StateTable:
    dw UpdateTitle          ; STATE_TITLE
    dw UpdatePlay           ; STATE_PLAY
    dw UpdateEnding         ; STATE_ENDING
    dw UpdateLab            ; STATE_LAB

CallHL:
    jp hl

; =============================================================================
; VBlank jobs: copy whatever changed onto the screen.
; The break between frames is only 10 screen lines long (lines 144-153). A job
; only starts if we're still in the first 5 of them, so it can't run past the
; end; otherwise its "dirty" flag stays set and it runs next frame. The seed
; tiles change every frame, so they go last and the rare jobs go first.
; =============================================================================
VBlankJobs:
    call ShakeScreen        ; first, while it's still early in VBlank
    ld a, [wMsgDirty]
    and a
    jr z, .msg2
    call RoomInVBlank
    ret c
    call DrawMessage
.msg2
    ld a, [wMsg2Dirty]
    and a
    jr z, .hud
    call RoomInVBlank
    ret c
    call DrawMessage2
.hud
    ld a, [wHudDirty]
    and a
    jr z, .menu
    call RoomInVBlank
    ret c
    call DrawHud
.menu
    ld a, [wMenuDirty]
    and a
    jr z, .lab
    call RoomInVBlank
    ret c
    call DrawMenuArrow
.lab
    ld a, [wLabDirty]
    and a
    jr z, .rows
    call RoomInVBlank
    ret c
    call DrawLabLines
.rows
    ; Play screen: up to two rows of the plant that changed or scrolled in.
    ld a, [wGameState]
    cp STATE_PLAY
    ret nz
    ld hl, wRowJobs
    call .rowJob
    ld hl, wRowJobs + 1
.rowJob
    ld a, [hl]
    cp $FF
    ret z
    call RoomInVBlank
    ret c
    ld a, [hl]
    ld [hl], $FF            ; job done
    jp DrawWorldRow

; ShakeScreen: a big clear shakes the screen for a moment. The background is
; nudged with the scroll registers, using ShakeTable (biggest nudges first,
; dying away). The Lab scrolls the screen itself, so it's left alone there.
; On the play screen this is also where the camera, the bottom panel and the
; sky shades are set, once per frame, while it's safe: the vertical scroll is
; the camera's height (its low byte: the map is a ring of 256 pixels), plus any
; shake.
ShakeScreen:
    ld a, [wGameState]
    cp STATE_LAB
    ret z
    ld c, 0                 ; c = vertical scroll before shaking
    cp STATE_PLAY
    jr nz, .notPlay
    ld a, [wCamY]
    ld c, a
    ld a, [wPanelY]
    ldh [rWY], a
.notPlay
    ld a, [wShake]
    and a
    jr z, .still
    dec a
    ld [wShake], a
    ld hl, ShakeTable
    add a, a                ; 2 bytes per step: Y, X
    ADD_A_TO_HL
    ld a, [hli]
    add a, c
    ldh [rSCY], a
    ld a, [hl]
    ldh [rSCX], a
    ret
.still
    ld a, c
    ldh [rSCY], a
    xor a
    ldh [rSCX], a
    ret

; Y and X nudges, read from the end backwards (the last pair is used first).
; A negative nudge ($FF = -1) shows the bottom edge of the map at the top for a
; moment, which is how a shake looks on real hardware too.
DEF SHAKE_TIME EQU 20
ShakeTable:
    db 0, 0,    0, 0,    1, 0,    0, 0,    $FF, 0
    db 1, 1,    0, 0,    $FF, $FF, 1, 0,   0, 1
    db $FE, 0,  2, $FF,  0, 1,    $FE, $FF, 2, 0
    db 0, $FE,  $FD, 1,  3, 0,    0, 2,    $FD, $FE
    ASSERT @ - ShakeTable == SHAKE_TIME * 2

; SetupShades: the background shades for the next frame (worked out after
; the game update; the VBlank interrupt puts them in, see VBlankHandler). Off the play screen:
; plain day shades all the way down. On it: the shades for the band at the top
; of the screen, then a list of lines where the STAT interrupt switches them
; (the haze and evening band edges, if they're on screen, and the bottom panel).
SetupShades:
    ld a, [wGameState]
    cp STATE_PLAY
    jr z, .play
    ld a, PAL_DAY
    ld [wNextTop], a
    ld a, $FF
    ld [wNextLine], a       ; no changes
    ret
.play
    ld a, [wCamRow]
    call BandShades
    ld [wNextTop], a        ; shades at the top of the screen
    ld hl, wNextSplits
    ld b, $FF               ; b = the first line to change on ($FF = none yet)
    ld a, DUSK_ROW
    ld c, PAL_HAZE          ; below the evening edge: haze
    call .edge
    ld a, HAZE_ROW
    ld c, PAL_DAY           ; below the haze edge: day
    call .edge
    ld a, [wPanelY]
    ld c, PAL_HUD           ; the bottom panel
    call .add
    ld [hl], $FF            ; end of the list
    ld a, b
    ld [wNextLine], a
    ret
.edge                       ; a = world row of a band edge, c = shades below it
    push hl                 ; (RowToScreen uses hl: keep our list pointer)
    call RowToScreen        ; (keeps bc)
    pop hl                  ; (pop leaves the carry flag alone)
    ret c                   ; not on screen
    and a
    ret z                   ; the very top line: already set above
    ld e, a
    ld a, [wPanelY]
    cp e
    ret c                   ; behind the panel
    ret z
    ld a, e
.add                        ; add "change to shades c on line a" to the list
    cp 144
    ret nc                  ; below the screen: nothing to change
    dec a                   ; the interrupt comes a line early: see StatHandler
    ld e, a
    ld a, b
    cp $FF
    jr nz, .notFirst
    ld b, e                 ; the first change: its line goes into rLYC
    jr .shades
.notFirst
    ld [hl], e              ; later ones: the line goes after the shades before it
    inc hl
.shades
    ld [hl], c
    inc hl
    ret

; BandShades: a = a world row. Returns the shades for its sky band.
BandShades:
    cp DUSK_ROW
    jr nc, .notDusk
    ld a, PAL_DUSK
    ret
.notDusk
    cp HAZE_ROW
    ld a, PAL_HAZE
    ret c
    ld a, PAL_DAY
    ret

; StatHandler: runs at the start of the line in rLYC, the line just above a
; change. It waits for the quiet gap at the end of that line (HBlank, when
; the screen isn't drawing) and switches to the next shades in the list, so
; the new shades start cleanly on the line below. Then it sets rLYC to the
; line of the change after that ($FF = none).
StatHandler:
    push af
    push bc
    push hl
    ld a, [wSplitIdx]
    add a, LOW(wSplits)
    ld l, a
    ld h, HIGH(wSplits)
    ld b, [hl]              ; b = the new shades
    inc hl
    ld a, [hl]
    ldh [rLYC], a           ; the next change's line
.notGap
    ldh a, [rSTAT]
    and %11                 ; the screen's mode: 0 = HBlank, the gap
    jr z, .notGap           ; (still in the gap of the line before? wait it out)
.drawing
    ldh a, [rSTAT]
    and %11
    jr nz, .drawing         ; wait for this line's gap
    ld a, b
    ldh [rBGP], a
    ld a, [wSplitIdx]
    add a, 2
    ld [wSplitIdx], a
    pop hl
    pop bc
    pop af
    reti

; RoomInVBlank: carry clear = still early in VBlank (lines 144-148): safe to
; start a job. Carry set = too late, wait for the next frame.
RoomInVBlank:
    ldh a, [rLY]
    sub 144                 ; lines into VBlank (wraps to a big number if < 144)
    cp 5                    ; carry set if 0-4...
    ccf                     ; ...flip it: carry clear means "go ahead"
    ret

; SetMessage / SetMessage2: show text de (12 letters) on message row 1 / 2 of
; the bottom panel. It's drawn at the next VBlank. (The panel only shows these
; rows while it's open: see OpenPanel in play.asm.)
SetMessage:
    ld a, e
    ld [wMsgPtr], a
    ld a, d
    ld [wMsgPtr + 1], a
    ld a, 1
    ld [wMsgDirty], a
    ret
SetMessage2:
    ld a, e
    ld [wMsg2Ptr], a
    ld a, d
    ld [wMsg2Ptr + 1], a
    ld a, 1
    ld [wMsg2Dirty], a
    ret

; DrawMessage / DrawMessage2: write the message rows in the window layer's
; map (row 0 is the score bar, rows 1 and 2 the messages).
; Only called when video memory is safe (VBlank or screen off).
DEF MSG_POS  EQU SCRN1 + SCRN_VY * 1 + 4
DEF MSG2_POS EQU SCRN1 + SCRN_VY * 2 + 4
DrawMessage:
    xor a
    ld [wMsgDirty], a
    ld a, [wMsgPtr]
    ld e, a
    ld a, [wMsgPtr + 1]
    ld d, a
    ld hl, MSG_POS
    jp PrintText
DrawMessage2:
    xor a
    ld [wMsg2Dirty], a
    ld a, [wMsg2Ptr]
    ld e, a
    ld a, [wMsg2Ptr + 1]
    ld d, a
    ld hl, MSG2_POS
    jp PrintText

; =============================================================================
; Helpers
; =============================================================================

; ScreenOff: wait for VBlank, then turn the screen off (the only safe moment).
ScreenOff:
    ldh a, [rLCDC]
    bit 7, a
    ret z                   ; already off
.wait
    ldh a, [rLY]
    cp 144
    jr c, .wait
    xor a
    ldh [rLCDC], a
    ret

; ScreenOn: background + sprites on; the window layer stays off (the Lab
; turns it on). Tiles at $8000, window map at $9C00.
ScreenOn:
    ld a, LCDCF_ON | LCDCF_WIN9C00 | LCDCF_BLK01 | LCDCF_OBJON | LCDCF_BGON
    ldh [rLCDC], a
    ret

; ScreenOnPlay: the same, plus the window layer (the play screen's bottom panel).
ScreenOnPlay:
    ld a, LCDCF_ON | LCDCF_WIN9C00 | LCDCF_WINON | LCDCF_BLK01 | LCDCF_OBJON | LCDCF_BGON
    ldh [rLCDC], a
    ret

; ClearSprites: hide all 40 sprites in our copy of the sprite table.
ClearSprites:
    ld hl, ShadowOAM
    ld bc, 4 * 40
    xor a
    jp MemFill

; ClearMap: blank the whole background map (screen off only).
ClearMap:
    ld hl, SCRN0
    ld bc, SCRN_VY * 32
    xor a
    jp MemFill

; Draw16x16: write a 16x16 picture (4 sprites) into the sprite table copy.
;   b = top, c = left (screen pixels), d = first tile, e = flags,
;   hl = first of 4 sprite slots. Leaves hl just after the 4th slot.
;   The sprite table stores Y + 16 and X + 8.
Draw16x16:
    ld a, b
    add a, 16
    ld b, a                 ; b = Y + 16
    ld a, c
    add a, 8
    ld c, a                 ; c = X + 8
    call .one               ; top-left
    ld a, c
    add a, 8
    ld c, a
    call .one               ; top-right
    ld a, b
    add a, 8
    ld b, a
    ld a, c
    sub 8
    ld c, a
    call .one               ; bottom-left
    ld a, c
    add a, 8
    ld c, a
    ; bottom-right falls into .one
.one
    ld a, b
    ld [hli], a
    ld a, c
    ld [hli], a
    ld a, d
    ld [hli], a
    inc d                   ; next tile for the next part
    ld a, e
    ld [hli], a
    ret

; Draw24x16: write a 24x16 picture (6 sprites: top row left to right, then
; the bottom row) into the sprite table copy. b = top, c = left, d = first tile,
; e = flags, hl = first of 6 sprite slots. Leaves hl just after the 6th slot.
Draw24x16:
    ld a, b
    add a, 16
    ld b, a                 ; b = Y + 16
    ld a, c
    add a, 8
    ld c, a                 ; c = X + 8
    call .row
    ld a, b
    add a, 8
    ld b, a
.row                        ; three sprites side by side
    push bc
    call .one
    call .one
    call .one
    pop bc
    ret
.one
    ld a, b
    ld [hli], a
    ld a, c
    ld [hli], a
    add a, 8
    ld c, a
    ld a, d
    ld [hli], a
    inc d
    ld a, e
    ld [hli], a
    ret

; Draw16x16Flip: the same, mirrored left-right (e should include OAMF_XFLIP).
; Each 8x8 part is mirrored by the hardware, but we also have to swap the left
; and right parts: the left sprite shows the top-RIGHT tile, and so on.
Draw16x16Flip:
    ld a, b
    add a, 16
    ld b, a
    ld a, c
    add a, 8
    ld c, a
    inc d                   ; top-right tile...
    call .one               ; ...on the left
    dec d                   ; top-left tile...
    ld a, c
    add a, 8
    ld c, a
    call .one               ; ...on the right
    ld a, b
    add a, 8
    ld b, a
    ld a, c
    sub 8
    ld c, a
    inc d
    inc d
    inc d                   ; bottom-right tile on the left
    call .one
    dec d                   ; bottom-left tile on the right
    ld a, c
    add a, 8
    ld c, a
.one
    ld a, b
    ld [hli], a
    ld a, c
    ld [hli], a
    ld a, d
    ld [hli], a
    ld a, e
    ld [hli], a
    ret

; HideSprites: hl = first slot, b = how many sprites to hide.
HideSprites:
    xor a
.loop
    ld [hli], a             ; Y = 0 puts the sprite off-screen
    ld [hli], a
    ld [hli], a
    ld [hli], a
    dec b
    jr nz, .loop
    ret

; NextRandom: returns a new random number in a (other registers are kept).
; A 16-bit "xorshift" generator: x ^= x << 7, x ^= x >> 9, x ^= x << 8.
; Shifting and mixing the bits like this visits all 65535 non-zero values.
NextRandom:
    push bc
    push de
    ld a, [wRandom]
    ld c, a                 ; c = low byte
    ld a, [wRandom + 1]
    ld b, a                 ; b = high byte
    ; x ^= x << 7: the high byte gets (b << 7) | (c >> 1), the low byte c << 7.
    ld a, b
    rrca
    and $80                 ; a = b << 7 (only bit 0 of b survives)
    ld e, a
    ld a, c
    srl a                   ; c >> 1
    or e
    xor b
    ld b, a
    ld a, c
    rrca
    and $80                 ; c << 7
    xor c
    ld c, a
    ; x ^= x >> 9: the low byte gets high >> 1.
    ld a, b
    srl a
    xor c
    ld c, a
    ; x ^= x << 8: the high byte gets the low byte.
    xor b
    ld b, a
    ld [wRandom + 1], a
    ld a, c
    ld [wRandom], a
    pop de
    pop bc
    ret

; ReadJoypad: read all 8 buttons into wJoyHeld, and which are new into
; wJoyPressed. The joypad is read in two halves: D-pad, then buttons.
; A "0" bit from the hardware means pressed, so we flip the bits (cpl).
ReadJoypad:
    ld a, %00100000         ; select the D-pad half
    ldh [rP1], a
    ldh a, [rP1]
    ldh a, [rP1]            ; read twice: the lines need a moment to settle
    cpl
    and $0F
    swap a                  ; D-pad goes in the high 4 bits
    ld b, a

    ld a, %00010000         ; select the buttons half (A, B, Select, Start)
    ldh [rP1], a
    ldh a, [rP1]
    ldh a, [rP1]
    ldh a, [rP1]
    ldh a, [rP1]
    ldh a, [rP1]
    ldh a, [rP1]            ; this half needs a little longer to settle
    cpl
    and $0F
    or b
    ld b, a                 ; b = everything held right now

    ld a, %00110000         ; deselect both halves
    ldh [rP1], a

    ld a, [wJoyHeld]        ; new presses = held now AND not held last frame
    cpl
    and b
    ld [wJoyPressed], a
    ld a, b
    ld [wJoyHeld], a
    ret

; VBlankHandler: runs every frame. Copies the sprite table (OAM DMA) and
; counts frames.
VBlankHandler:
    push af
    push bc
    push de
    push hl
    call hOAMDMA
    ; This frame's sky shades: the top shades now, then the list of changes
    ; for the STAT interrupt (copied, so the game can work out the next
    ; frame's list while this one is being shown).
    ld a, [wNextTop]
    ldh [rBGP], a
    ld a, [wNextLine]
    ldh [rLYC], a
    ld hl, wNextSplits
    ld de, wSplits
    ld b, 8
.copy
    ld a, [hli]
    ld [de], a
    inc de
    dec b
    jr nz, .copy
    xor a
    ld [wSplitIdx], a
    ld hl, wFrameCount
    inc [hl]
    ld a, 1
    ld [wVBlankDone], a
    pop hl
    pop de
    pop bc
    pop af
    reti

; The OAM DMA routine. It gets copied to high RAM at start-up, because during
; the copy the CPU can only run code from high RAM.
OAMDMARoutine:
    ld a, HIGH(ShadowOAM)
    ldh [rDMA], a           ; start the copy (160 bytes)
    ld a, 40                ; wait ~160 cycles for it to finish
.wait
    dec a
    jr nz, .wait
    ret
OAMDMARoutineEnd:
    ASSERT OAMDMARoutineEnd - OAMDMARoutine == 10, "update hOAMDMA size"

; MemCopy: copy bc bytes from de to hl.
MemCopy:
    ld a, [de]
    ld [hli], a
    inc de
    dec bc
    ld a, b
    or c
    jr nz, MemCopy
    ret

; MemFill: fill bc bytes at hl with the value in a.
MemFill:
    ld d, a
.loop
    ld a, d
    ld [hli], a
    dec bc
    ld a, b
    or c
    jr nz, .loop
    ret

; PrintText: copy text from de to the background map at hl, until $FF.
PrintText:
    ld a, [de]
    cp $FF
    ret z
    ld [hli], a
    inc de
    jr PrintText

; PrintAt: like PrintText, but the screen position comes as row b, column c.
PrintAt:
    ld h, 0
    ld l, b
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl              ; hl = row * 32
    ld a, c
    ADD_A_TO_HL
    ld a, h
    add a, HIGH(SCRN0)
    ld h, a                 ; + $9800
    jr PrintText

; TwoDigits: a = 0-99. Returns b = tens digit tile, a = ones digit tile.
TwoDigits:
    ld b, TILE_DIGIT0
.tens
    cp 10
    jr c, .ones
    sub 10
    inc b
    jr .tens
.ones
    add a, TILE_DIGIT0
    ret

; PrintBCD: a = two decimal digits (BCD, e.g. $42). Writes 2 digit tiles at hl.
PrintBCD:
    push af
    swap a                  ; first digit is in the high 4 bits
    and $0F
    add a, TILE_DIGIT0
    ld [hli], a
    pop af
    and $0F
    add a, TILE_DIGIT0
    ld [hli], a
    ret

; PrintScore: write a score (de = its 2 BCD bytes, low byte first) as 5 digit
; tiles at hl. Scores are stored divided by 10, so the 5th digit is always 0.
PrintScore:
    inc de
    ld a, [de]              ; high byte: thousands and hundreds of (score / 10)
    call PrintBCD
    dec de
    ld a, [de]
    call PrintBCD
    ld a, TILE_DIGIT0
    ld [hli], a
    ret

; PrintHex: a = a byte. Writes it as 2 hex digit tiles (0-9, A-F) at hl.
PrintHex:
    push af
    swap a
    call .digit
    pop af
.digit
    and $0F
    push hl
    ld hl, HexDigits
    ADD_A_TO_HL
    ld a, [hl]
    pop hl
    ld [hli], a
    ret
HexDigits: db "0123456789ABCDEF"

; =============================================================================
; Text (letters become tile numbers through charmap.inc)
; =============================================================================
TextTitle:      db "KERNEL DROP", $FF
TextSeries:     db "KETTLE CLASSICS", $FF
TextPressStart: db "PRESS START", $FF
TextStory:      db "STORY", $FF
TextEndlessMenu:db "ENDLESS", $FF
TextHi:         db "HI ", $FF
TextScore:      db "SCORE ", $FF
; Score bar: stage number at column 6, height at 9, goal at 12, score at 15.
TextHud:        db "STAGE 00 00/00 00000"
; Message line texts are 12 characters so they fully replace each other.
TextPause:       db "   PAUSE    ", $FF
TextBlank12:     db "            ", $FF
TextNoBites:     db "NO BUG BITES", $FF
TextStageClear:  db "STAGE CLEAR ", $FF
TextTryAgain:    db " TRY AGAIN  ", $FF
TextGameOver:    db " GAME OVER  ", $FF
TextKipReady:    db "KIP IS READY", $FF
TextPressStart12:db "PRESS START ", $FF
TextStageNum:    db "  STAGE 00  ", $FF   ; Endless: digits filled in at 8-9
TextEndless:     db "  ENDLESS   ", $FF

INCLUDE "title.asm"
INCLUDE "play.asm"
INCLUDE "sound.asm"
INCLUDE "lab.asm"
INCLUDE "save.asm"
