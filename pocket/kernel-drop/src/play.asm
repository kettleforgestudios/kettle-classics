; =============================================================================
; The game (pulled into main.asm with INCLUDE)
;
; Play screen:  D-pad left/right moves the cloud, up/down raises/lowers it
;               (higher = drops scatter more). A = one drop. Hold B = pour.
;               After a long pour the cloud is tired for a moment (turns pale).
;               Start = pause. Select = tip view (a water gauge by the bud).
;
; A seed sits in the soil. Its growing tip (the bud) drinks every drop that
; hits it, and once it has enough water the plant grows one piece: usually up,
; and now and then it WANDERS left or right for a few pieces, so you have to
; follow it with the cloud. There is only ever one bud: the only reasons to
; stop watering it are to splash a bug or to follow it when it moves. A bud
; left dry too long WILTS. The screen scrolls up to follow the plant. Grow it
; to the stage's goal height to clear the stage; if the bud wilts first, the
; stage is lost.
;
; Bugs fly in and chew the stem. Splash a bug to knock it off. If it chews all
; the way through, everything above the bite falls off and is lost (height and
; points), and the stump becomes the new bud.
;
; How the plant is stored (see main.asm):
;   wGrid   which tile is in every spot of the 20 x 64 world (0 = sky)
;   wCells  the list of pieces in the order they grew: column, row, the piece
;           it grew from (its "parent"), and which edges join other pieces
;   wTips   up to 4 buds: which piece, how much water, and so on
; Because every piece comes after its parent in the list, one pass from the
; bite onwards finds every piece that falls (a piece falls if its parent falls).
; =============================================================================

; -----------------------------------------------------------------------------
; Stage data
; -----------------------------------------------------------------------------
DEF TW_SUN   EQU 1 << TWISTB_SUN
DEF TW_WIND  EQU 1 << TWISTB_WIND
DEF TW_BUGS  EQU 1 << TWISTB_BUGS
DEF TW_SWARM EQU 1 << TWISTB_SWARM

; Story stages (STAGE_SIZE = 9 bytes each): name text, hint text, twists,
; frames between dryings, goal height, wander odds (out of 16, per piece),
; longest wander (extra sideways pieces after the first, 0-3).
StoryStages:
    dw TextStage1, TextHint1
    db 0, 24, 16, 2, 1
    dw TextStage2, TextHint2
    db TW_SUN, 22, 22, 2, 2
    dw TextStage3, TextHint3
    db TW_WIND, 22, 26, 3, 2
    dw TextStage4, TextHint4
    db TW_BUGS, 22, 30, 3, 2
    dw TextStage5, TextHint5
    db TW_BUGS | TW_SWARM | TW_SUN, 22, 36, 3, 3
    dw TextStage6, TextHint6
    db TW_SUN | TW_WIND | TW_BUGS, 20, 44, 4, 3   ; Kip's stage (the last one)
StoryStagesEnd:
    ASSERT StoryStagesEnd - StoryStages == STAGE_SIZE * STORY_STAGES

; Endless: which twists may appear, for stage 1, 2, 3, 4 and 5+.
EndlessTwists:
    db 0, TW_SUN, TW_SUN | TW_WIND, TW_SUN | TW_WIND | TW_BUGS
    db TW_SUN | TW_WIND | TW_BUGS | TW_SWARM

PURGE TW_SUN, TW_WIND, TW_BUGS, TW_SWARM

TextStage1: db "FIRST SPROUT", $FF
TextHint1:  db "GROW TO 16  ", $FF
TextStage2: db " SUNNY DAY  ", $FF
TextHint2:  db "SUN DRIES UP", $FF
TextStage3: db "   WINDY    ", $FF
TextHint3:  db "AIM UPWIND  ", $FF
TextStage4: db "    BUGS    ", $FF
TextHint4:  db "SPLASH BUGS ", $FF
TextStage5: db "  TWO BUGS  ", $FF
TextHint5:  db "AND SUN TOO ", $FF
TextStage6: db "  KIP CORN  ", $FF
TextHint6:  db "GROW TO 44  ", $FF

; -----------------------------------------------------------------------------
; Starting a stage
; -----------------------------------------------------------------------------

; StartStage: set up stage wStage of mode wMode and show its name. Used for
; the first stage, the next one, and trying a stage again.
StartStage:
    call ScreenOff
    call ClearSprites
    ld a, STATE_PLAY
    ld [wGameState], a
    ; Clear every round variable (wRoundStart ... wRoundEnd in main.asm) and
    ; the whole plant.
    ld hl, wRoundStart
    ld bc, wRoundEnd - wRoundStart
    xor a
    call MemFill
    ld hl, wGrid
    ld bc, wPlantEnd - wGrid
    xor a
    call MemFill
    ld [wTuneTimer], a      ; stop any tune still playing
    ld a, $FF
    ld [wRowJobs], a        ; no rows waiting to be drawn
    ld [wRowJobs + 1], a
    ld a, CLOUD_START_X
    ld [wCloudX], a
    ld a, CLOUD_START_Y
    ld [wCloudY], a
    ld a, INTRO_TIME
    ld [wIntroTimer], a
    ld a, SUN_TIME
    ld [wSunTimer], a
    ld a, 1
    ld [wWindTimer], a      ; a windy stage picks its first wind right away
    ld a, BUG_WAIT / 2
    ld [wBugs + B_TIMER], a ; the first bug comes after about 2.5 seconds
    ld a, BUG_WAIT + 60
    ld [wBugs + BUG_SIZE + B_TIMER], a
    call StopMusic
    call LoadStage
    call PlantSeed
    ; The screen is off, so everything can be drawn right now.
    call DrawPlayScreen
    call DrawMessage
    call DrawMessage2
    call BuildHud
    call DrawHud
    call OpenPanel
    ldh [rWY], a
    ld a, [wCamY]
    ldh [rSCY], a
    call UpdateScreenSpots
    call DrawPlaySprites
    QUEUE_SFX SFXB_START
    jp ScreenOnPlay

; LoadStage: twists, drying speed, goal, and the stage's texts.
LoadStage:
    xor a
    ld [wKipStage], a
    ld a, [wMode]
    and a
    jr nz, .endless
    ; Story: hl = StoryStages + stage * STAGE_SIZE
    ld hl, StoryStages
    ld a, [wStage]
    cp STORY_STAGES - 1
    jr c, .notKip
    ld b, a
    ld a, 1
    ld [wKipStage], a       ; the last stage: Kip's corn grows on top
    ld a, b
.notKip
    and a
    jr z, .found
    ld b, a
    ld de, STAGE_SIZE
.mul
    add hl, de
    dec b
    jr nz, .mul
.found
    ld a, [hli]
    ld e, a
    ld a, [hli]
    ld d, a
    push hl
    call SetMessage         ; stage name
    pop hl
    ld a, [hli]
    ld e, a
    ld a, [hli]
    ld d, a
    push hl
    call SetMessage2        ; hint
    pop hl
    ld a, [hli]
    ld [wStageFlags], a
    ld a, [hli]
    ld [wStageDry], a
    ld a, [hli]
    ld [wTarget], a
    ld a, [hli]
    ld [wWanderOdds], a
    ld a, [hl]
    ld [wWanderLen], a
    ret

.endless
    ; Twists: none on stage 1, then a random mix that grows (EndlessTwists).
    ld a, [wStage]
    cp 4
    jr c, .few
    ld a, 4
.few
    ld hl, EndlessTwists
    ADD_A_TO_HL
    ld b, [hl]
    call NextRandom
    and b
    ld [wStageFlags], a
    ; Drying: every 22 frames on stage 1, one frame faster each stage, never
    ; faster than every 12 frames.
    ld a, [wStage]
    ld b, a
    ld a, 22
    sub b
    jr c, .fastest
    cp 12
    jr nc, .dry
.fastest
    ld a, 12
.dry
    ld [wStageDry], a
    ; Goal: 16 on stage 1, 4 more each stage, at most 56.
    ld a, [wStage]
    cp 10
    jr c, .goal
    ld a, 10
.goal
    add a, a
    add a, a
    add a, 16
    ld [wTarget], a
    ; Wandering: 2 in 16 on stages 1-2 (up to 2 extra pieces), then 3 in 16
    ; (up to 3 extra pieces).
    ld a, [wStage]
    cp 2
    ld a, 2
    jr c, .wander
    inc a
.wander
    ld [wWanderOdds], a
    ld [wWanderLen], a
    ; "  STAGE nn  " built in RAM, then "  ENDLESS   ".
    ld hl, wMsgBuf
    ld de, TextStageNum
    ld bc, 13
    call MemCopy
    ld a, [wStage]
    inc a
    call TwoDigits
    ld hl, wMsgBuf + 8
    ld [hl], b
    inc hl
    ld [hl], a
    ld de, wMsgBuf
    call SetMessage
    ld de, TextEndless
    jp SetMessage2

; BackdropTile: b = world row, c = column. Returns a = the background
; picture for that square when there's no plant on it: the goal line, the
; farm scenery near the ground, a big cloud, a star high up, or plain sky (0).
; Keeps bc, de and hl.
; (The sky's colour itself isn't in the tiles: it comes from the shades that
; change partway down the screen, see SetupShades in main.asm.)
BackdropTile:
    ld a, [wGoalRow]
    cp b
    jr nz, .notGoal
    ld a, TILE_GOAL
    ret
.notGoal
    ld a, b
    cp HORIZON_ROW
    jr c, .sky
    ; Scenery: look it up in HorizonMap (8 rows of 20, 0 = sky).
    push hl
    push de
    sub HORIZON_ROW         ; a = scenery row 0-7
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl              ; x4
    ld e, l
    ld d, h
    add hl, hl
    add hl, hl              ; x16
    add hl, de              ; x20
    ld e, c
    ld d, 0
    add hl, de
    ld de, HorizonMap
    add hl, de
    ld a, [hl]
    pop de
    pop hl
    ret
.sky
    cp DUSK_ROW
    jr c, .stars
    jr nz, .notDuskFade
    ld a, TILE_FADE         ; the top row of the haze: the evening fades in
    ret
.notDuskFade
    cp HAZE_ROW
    jr nz, .notHazeFade
    ld a, TILE_FADE + 1     ; the top row of the day: the haze fades in
    ret
.notHazeFade
    ; Big clouds: one in each block of 6 rows from row 26 down to the
    ; scenery, two rows tall and four wide, at a column from a little table.
    sub DUSK_ROW + 2        ; a = rows below the first cloud block
    jr c, .empty
    push de
    ld d, 0                 ; d = block number
.block
    cp 6
    jr c, .inBlock
    sub 6
    inc d
    jr .block
.inBlock
    ld e, a                 ; e = row inside the block (0-5)
    cp 2
    jr nc, .noCloud         ; only rows 0 and 1 of a block have a cloud
    push hl
    ld a, d
    ld hl, CloudCols
    ADD_A_TO_HL
    ld a, c
    sub [hl]                ; a = column inside the cloud
    pop hl
    cp 4
    jr nc, .noCloud
    bit 0, e
    jr z, .top
    add a, 4                ; the bottom half's tiles come after the top's
.top
    add a, TILE_SKYCLOUD
    pop de
    ret
.noCloud
    pop de
.empty
    xor a
    ret
.stars
    ; Stars: each evening row has a big star and a small one, at columns
    ; looked up in StarCols (a row's small star uses the entry 7 rows on).
    push hl
    ld a, b
    ld hl, StarCols
    ADD_A_TO_HL
    ld a, [hl]
    cp c
    jr z, .bigStar
    ld a, b
    add a, 7
    ld hl, StarCols
    ADD_A_TO_HL
    ld a, [hl]
    pop hl
    cp c
    jr nz, .empty
    ld a, TILE_STAR + 1     ; small star
    ret
.bigStar
    pop hl
    ld a, TILE_STAR
    ret

; A scattered column (0-19) for each evening row; $FF = no star.
StarCols:
    db 3, 15, $FF, 9, 18, 1, 12, $FF, 6, 16, 0, 11, $FF, 4, 19, 8
    db 13, 2, $FF, 17, 7, 10, 5, 14, 1, 18, 9, 3, 15, 6, 12, 0

; The left column of the big cloud in each 6-row block (from row 26 down).
; They stay near the edges, where the plant grows less.
CloudCols:
    db 1, 15, 2, 14, 0

; PlantSeed: the soil, the seed (the first piece of plant, and the first bud)
; and the camera looking at it.
PlantSeed:
    ; Soil across the bottom two rows of the world.
    ld b, GROUND_ROW
    ld c, 0
    call GridAddress
    ld bc, WORLD_COLS
    ld a, TILE_SOIL_TOP
    call MemFill
    ld b, GROUND_ROW + 1
    ld c, 0
    call GridAddress
    ld bc, WORLD_COLS
    ld a, TILE_SOIL
    call MemFill
    ; The goal line's row, then the sky and scenery above the soil, row by
    ; row (BackdropTile picks the picture for each square).
    ld a, [wTarget]
    ld b, a
    ld a, GROUND_ROW
    sub b
    ld [wGoalRow], a
    ; Then the sky and scenery above the soil. This draws the same picture
    ; BackdropTile gives square by square, but a whole kind at a time, which
    ; is much quicker (the stage would take a while to appear otherwise).
    ld hl, wGrid
    ld bc, WORLD_COLS * HORIZON_ROW
    xor a
    call MemFill            ; plain sky...
    ld hl, wGrid + WORLD_COLS * HORIZON_ROW
    ld de, HorizonMap
    ld bc, WORLD_COLS * (GROUND_ROW - HORIZON_ROW)
    call MemCopy            ; ...the farm scenery near the ground...
    ld hl, wGrid + WORLD_COLS * DUSK_ROW
    ld bc, WORLD_COLS
    ld a, TILE_FADE
    call MemFill            ; ...the band edges fading in...
    ld hl, wGrid + WORLD_COLS * HAZE_ROW
    ld bc, WORLD_COLS
    ld a, TILE_FADE + 1
    call MemFill
    ; ...two stars in each evening row (the small one first, so a big one
    ; wins if they land on the same square, as in BackdropTile)...
    ld b, 0
.starRow
    ld a, b
    add a, 7
    ld e, TILE_STAR + 1
    call .star
    ld a, b
    ld e, TILE_STAR
    call .star
    inc b
    ld a, b
    cp DUSK_ROW
    jr c, .starRow
    ; ...and a big cloud in each block of 6 rows from row 26.
    ld b, DUSK_ROW + 2
    ld de, CloudCols
.cloud
    ld a, [de]
    ld c, a
    call GridAddress
    ld a, TILE_SKYCLOUD
    call .cloudRow          ; the top half...
    push de
    ld de, WORLD_COLS - 4
    add hl, de              ; (the same columns, one row down)
    pop de
    call .cloudRow          ; ...and the bottom half
    inc de
    ld a, b
    add a, 6
    ld b, a
    cp HORIZON_ROW
    jr c, .cloud
    ; The goal line goes over everything.
    ld a, [wGoalRow]
    ld b, a
    ld c, 0
    call GridAddress
    ld bc, WORLD_COLS
    ld a, TILE_GOAL
    call MemFill
    jr .grassTop
.cloudRow                   ; 4 tiles from a at hl (a and hl move on)
    ld c, 4
.cloudTile
    ld [hli], a
    inc a
    dec c
    jr nz, .cloudTile
    ret
.star                       ; star e in row b, at column StarCols[a] ($FF = none)
    ld hl, StarCols
    ADD_A_TO_HL
    ld a, [hl]
    cp $FF
    ret z
    ld c, a
    call GridAddress
    ld [hl], e
    ret
.grassTop
    ; Two kinds of grass on top of the soil, every other square, so it
    ; doesn't look like one tile stamped over and over.
    ld b, GROUND_ROW
    ld c, 1
    call GridAddress
    ld b, WORLD_COLS / 2
.grass
    ld [hl], TILE_SOIL_TOP + 1
    inc hl
    inc hl
    dec b
    jr nz, .grass
    ; The seed: piece 0, joined down into the soil.
    ld b, ROOT_ROW
    ld c, ROOT_COL
    ld d, $FF               ; no parent
    ld e, PLANT_DOWN
    call AddCell
    ld a, ROOT_ROW
    ld [wTopRow], a
    ld a, GROUND_ROW - ROOT_ROW
    ld [wHeight], a
    ; Bud 0 sits on it.
    ld hl, wTips
    ld [hl], TIP_GROWING
    inc l
    ld [hl], 0              ; T_CELL: piece 0
    inc l
    ld [hl], START_WATER    ; T_WATER
    xor a
    call RenderCell
    ; Point the camera straight at it (no gliding at the start).
    call CameraTarget       ; bc = where the camera wants to be
    ld a, c
    ld [wCamY], a
    ld a, b
    ld [wCamY + 1], a
    call CamRowOf
    ld [wCamRow], a
    jp UpdateGroundY

; DrawPlayScreen: the visible rows of the world, and a blank bottom panel
; (screen off only).
DrawPlayScreen:
    call ClearMap
    ld a, [wCamRow]
    ld c, a
    ld b, 19                ; 17 rows show, plus a spare at each end
.row
    ld a, c
    cp WORLD_ROWS
    jr nc, .rowsDone
    push bc
    call DrawWorldRow
    pop bc
    inc c
    dec b
    jr nz, .row
.rowsDone
    ld hl, wRowDirty        ; everything visible is drawn now
    ld bc, WORLD_ROWS
    xor a
    call MemFill
    ld hl, SCRN1            ; the panel: score bar and two message rows
    ld bc, SCRN_VY * 3
    xor a
    jp MemFill

; OpenPanel / ClosePanel: slide the two message rows of the bottom panel
; into / out of view (the window moves at the next VBlank). Returns a = new top.
OpenPanel:
    ld a, PANEL_OPEN
    ld [wPanelY], a
    ret
ClosePanel:
    ld a, PANEL_SHUT
    ld [wPanelY], a
    ret

; -----------------------------------------------------------------------------
; The score bar (top row of the bottom panel)
; -----------------------------------------------------------------------------

; BuildHud: prepare "STAGE nn hh/gg sssss" in wHudBuf (stage, height, goal,
; score); drawn at the next VBlank.
BuildHud:
    ld hl, wHudBuf
    ld de, TextHud
    ld bc, 20
    call MemCopy
    ld a, [wStage]
    inc a                   ; players count stages from 1
    call TwoDigits
    ld hl, wHudBuf + 6
    ld [hl], b
    inc hl
    ld [hl], a
    ld a, [wHeight]
    call TwoDigits
    ld hl, wHudBuf + 9
    ld [hl], b
    inc hl
    ld [hl], a
    ld a, [wTarget]
    call TwoDigits
    ld hl, wHudBuf + 12
    ld [hl], b
    inc hl
    ld [hl], a
    ld hl, wHudBuf + 15
    ld de, wScore
    call PrintScore
    ld a, 1
    ld [wHudDirty], a
    ret

; DrawHud: copy the score bar into the window layer's top row.
; Only called when video memory is safe (VBlank or screen off).
DrawHud:
    xor a
    ld [wHudDirty], a
    ld hl, SCRN1
    ld de, wHudBuf
    ld b, 20
.copy
    ld a, [de]
    inc de
    ld [hli], a
    dec b
    jr nz, .copy
    ret

; AddScore: add a (BCD, in tens of points) to the score, and redraw the bar.
AddScore:
    ld hl, wScore
    ld b, a
    ld a, [hl]
    add a, b
    daa                     ; fix the result back into two decimal digits
    ld [hli], a
    ld a, [hl]
    adc a, 0                ; carry into the high byte
    daa
    ld [hl], a
    jr nc, .ok
    ld a, $99               ; went past 9999: stay at the maximum
    ld [hld], a
    ld [hl], a
.ok
    jp BuildHud

; SubScore: take a (a plain count, not BCD) tens of points off the score,
; never below 0, and redraw the bar.
SubScore:
    and a
    jp z, BuildHud
    ld c, a
.one
    ld hl, wScore
    ld a, [hli]
    or [hl]
    jp z, BuildHud          ; already 0
    dec hl
    ld a, [hl]
    sub 1
    daa                     ; daa also fixes up a subtraction
    ld [hli], a
    ld a, [hl]
    sbc a, 0                ; borrow from the high byte
    daa
    ld [hl], a
    dec c
    jr nz, .one
    jp BuildHud

; -----------------------------------------------------------------------------
; Every frame on the play screen
; -----------------------------------------------------------------------------
UpdatePlay:
    ; --- Stage intro: the name shows and nothing moves. Start skips it. ---
    ld a, [wIntroTimer]
    and a
    jr z, .noIntro
    dec a
    ld b, a
    ld a, [wJoyPressed]
    bit PADB_START, a
    jr z, .wait
    ld b, 0
.wait
    ld a, b
    ld [wIntroTimer], a
    and a
    jp nz, DrawPlaySprites
    ; Intro over: tuck the messages away and start the music.
    call ClosePanel
    ld hl, SongPlay
    jp StartMusic

.noIntro
    ; --- Round over: falling pieces finish; Start goes on. ---
    ld a, [wGameOver]
    and a
    jr z, .playing
    call MovePieces
    call PrepareRowJobs
    call DrawPlaySprites
    call DrawKipOnCorn
    ld a, [wJoyPressed]
    bit PADB_START, a
    jp nz, NextAfterResult
    ret

.playing
    ; Start: pause / unpause (the text is drawn at the next VBlank).
    ld a, [wJoyPressed]
    bit PADB_START, a
    jr z, .noPause
    QUEUE_SFX SFXB_PAUSE
    xor a
    ldh [rNR30], a          ; hush the music (it carries on with the next note)
    ld a, [wPaused]
    xor 1
    ld [wPaused], a
    jr z, .unpause
    ld de, TextPause
    call SetMessage
    ld de, TextBlank12
    call SetMessage2
    call OpenPanel
    jr .noPause
.unpause
    call ClosePanel
.noPause
    ld a, [wPaused]
    and a
    ret nz                  ; paused: nothing moves

    ; Select: tip view on / off.
    ld a, [wJoyPressed]
    bit PADB_SELECT, a
    jr z, .noSelect
    ld a, [wMoistureView]
    xor 1
    ld [wMoistureView], a
.noSelect
    call MoveCloud
    call MakeRain
    call UpdateWind
    call UpdateCamera
    call UpdateScreenSpots
    call MoveDrops
    call UpdateSun
    call UpdateBugs
    call MovePieces
    call UpdateTips
    call PrepareRowJobs
    jp DrawPlaySprites

; NextAfterResult: Start was pressed on the result.
NextAfterResult:
    ld a, [wMode]
    and a
    jr nz, .endless
    ld a, [wResult]
    and a
    jp z, StartStage        ; Story, not cleared: try the same stage again
    ld a, [wStage]
    cp STORY_STAGES - 1
    jp nc, EnterEnding      ; that was the last stage
    inc a
    ld [wStage], a
    jp StartStage
.endless
    ld a, [wResult]
    and a
    jr z, .over
    ld a, [wStage]
    cp 98                   ; the bar shows two digits: stay on stage 99
    jr nc, .same
    inc a
    ld [wStage], a
.same
    jp StartStage
.over
    call UpdateHiScore
    jp EnterTitle

; -----------------------------------------------------------------------------
; Cloud and rain
; -----------------------------------------------------------------------------

; MoveCloud: D-pad moves the cloud one pixel per frame, inside the limits.
MoveCloud:
    ld a, [wJoyHeld]
    ld b, a
    ld hl, wCloudX
    bit PADB_LEFT, b
    jr z, .notLeft
    ld a, [hl]
    cp CLOUD_MIN_X + 1
    jr c, .notLeft
    dec [hl]
.notLeft
    bit PADB_RIGHT, b
    jr z, .notRight
    ld a, [hl]
    cp CLOUD_MAX_X
    jr nc, .notRight
    inc [hl]
.notRight
    ld hl, wCloudY
    bit PADB_UP, b
    jr z, .notUp
    ld a, [hl]
    cp CLOUD_TOP + 1
    jr c, .notUp
    dec [hl]
.notUp
    bit PADB_DOWN, b
    ret z
    ld a, [hl]
    cp CLOUD_LOW
    ret nc
    inc [hl]
    ret

; MakeRain: A = one drop (with a short delay), hold B = pour.
MakeRain:
    ; Count down the delays.
    ld hl, wDropDelay
    ld a, [hl]
    and a
    jr z, .delayDone
    dec [hl]
.delayDone
    ld hl, wTiredTimer
    ld a, [hl]
    and a
    jr z, .rested
    dec [hl]
.rested
    ; A: single drop.
    ld a, [wJoyPressed]
    bit PADB_A, a
    jr z, .noA
    ld a, [wDropDelay]
    and a
    jr nz, .noA
    ld a, A_DELAY
    ld [wDropDelay], a
    call SpawnDrop
.noA
    ; B held: pour, unless the cloud is tired.
    ld a, [wJoyHeld]
    bit PADB_B, a
    jr nz, .pouring
    xor a
    ld [wPourTimer], a      ; B let go: the pour counter resets
    ret
.pouring
    ld a, [wTiredTimer]
    and a
    ret nz                  ; tired: no rain
    ld hl, wPourTimer
    inc [hl]
    ld a, [hl]
    cp POUR_LIMIT
    jr c, .keepPouring
    xor a                   ; poured too long: rest
    ld [hl], a
    ld a, TIRED_TIME
    ld [wTiredTimer], a
    QUEUE_SFX SFXB_TIRED
    ret
.keepPouring
    and POUR_EVERY - 1      ; one drop every POUR_EVERY frames
    ret nz
    ; fall through to SpawnDrop

; SpawnDrop: put a new drop under the cloud, if there's a free slot.
; Higher cloud = drops scatter further left/right.
SpawnDrop:
    ld hl, wDrops
    ld b, MAX_DROPS
.find
    ld a, [hl]
    and a                   ; Y = 0 means this slot is free
    jr z, .found
    inc hl
    inc hl
    dec b
    jr nz, .find
    ret                     ; all 8 drops are in the air
.found
    ; Its speed starts slow (and its leftover fraction at 0). Slot number =
    ; MAX_DROPS - b, the same way MoveDrops counts.
    push hl
    ld a, MAX_DROPS
    sub b
    ld e, a
    ld d, 0
    ld hl, wDropSpeed
    add hl, de
    ld [hl], DROP_START
    ld hl, wDropFrac
    add hl, de
    ld [hl], 0
    pop hl
    ; Y: just under the cloud.
    ld a, [wCloudY]
    add a, 12
    ld [hli], a
    ; How far drops can scatter, from the cloud's height:
    ;   low (Y >= 32): 0, middle (Y >= 16): 0-3, high: 0-7 pixels.
    ld a, [wCloudY]
    ld c, 0
    cp 32
    jr nc, .gotSpread
    ld c, 3
    cp 16
    jr nc, .gotSpread
    ld c, 7
.gotSpread
    ; X = cloud middle - 4 + random(0..c) - c/2
    call NextRandom
    and c
    ld b, a
    ld a, c
    srl a
    ld e, a                 ; e = c / 2
    ld a, [wCloudX]
    add a, 8                ; cloud is 24 wide, drop is 8: centre it
    add a, b
    sub e
    ld [hl], a
    ret

; MoveDrops: every drop falls (and drifts in the wind). A drop that hits a
; bug knocks it off; a drop that hits a bud waters it; a drop that reaches the
; soil (or the bottom panel) is gone.
MoveDrops:
    ld hl, wDrops
    ld b, MAX_DROPS
    ld c, 0                 ; count of drops still falling
.loop
    ld a, [hl]
    and a
    jr z, .next             ; unused slot
    call FallStep           ; e = whole pixels to fall this frame
    ld a, [hl]
    add a, e
    ld [hl], a
    call DropWind
    call DropHitsBug
    jr c, .gone
    call DropHitsTip
    jr c, .gone
    ld a, [wGroundY]
    ld e, a
    ld a, [hl]
    add a, 6                ; the drop's bottom
    cp e
    jr c, .stillFalling
.gone
    ld [hl], 0              ; Y = 0: the drop is gone
    jr .next
.stillFalling
    inc c
.next
    inc hl
    inc hl
    dec b
    jr nz, .loop
    ld a, c
    ld [wActiveDrops], a
    ret

; FallStep: hl = a drop, b = MAX_DROPS - its slot number (as in MoveDrops).
; Speeds the drop up a little (gravity), adds its speed to its leftover
; fraction, and returns e = the whole pixels it falls this frame (the rest is
; kept for next frame). Keeps b, c and hl.
FallStep:
    push hl
    push bc
    ld a, MAX_DROPS
    sub b
    ld c, a
    ld b, 0
    ld hl, wDropSpeed
    add hl, bc
    ld a, [hl]
    cp DROP_TOP
    jr nc, .topSpeed
    add a, DROP_GRAVITY
    ld [hl], a
.topSpeed
    ld e, a                 ; e = speed in 1/16ths
    ld hl, wDropFrac
    add hl, bc
    ld a, [hl]
    add a, e                ; leftover + speed (at most 15 + 64, no overflow)
    ld e, a
    and $0F
    ld [hl], a              ; keep what's under a whole pixel
    ld a, e
    swap a                  ; divide by 16...
    and $0F                 ; ...= whole pixels
    ld e, a
    pop bc
    pop hl
    ret

; DropWind: hl = a drop. Every 4th frame the wind pushes it 1 pixel sideways,
; but never off the screen. Keeps every register except a.
DropWind:
    ld a, [wWind]
    and a
    ret z                   ; calm
    ld a, [wFrameCount]
    and 3
    ret nz
    push hl
    inc hl                  ; X
    ld a, [wWind]           ; +1 or -1 ($FF)
    add a, [hl]
    cp 153                  ; 153-255 = went past an edge (or wrapped below 0)
    jr nc, .edge
    ld [hl], a
.edge
    pop hl
    ret

; DropHitsTip: hl = a drop. If it hits a growing bud, the bud drinks and the
; drop is used up: returns carry set. Keeps hl, b and c.
;   A hit: the drop's bottom is in the bud's top 10 pixels, and the drop's
;   middle is within 2 pixels of the bud's 8-pixel-wide spot.
DropHitsTip:
    push bc
    push hl
    ld a, [hli]
    add a, 6
    ld d, a                 ; d = the drop's bottom
    ld a, [hl]
    add a, 6
    ld e, a                 ; e = the drop's middle + 2
    ld hl, wTipScreen
    ld c, 0                 ; c = which tip
.loop
    ld a, [hli]             ; tip's Y on screen (0 = not a growing bud on screen)
    and a
    jr z, .skip
    ld b, a
    ld a, d
    sub b
    cp 10
    jr nc, .skip
    ld b, [hl]              ; tip's X
    ld a, e
    sub b
    cp 12
    jr c, .hit
.skip
    inc hl
    inc c
    ld a, c
    cp MAX_TIPS
    jr nz, .loop
    pop hl
    pop bc
    and a                   ; carry clear: no hit
    ret
.hit
    ld a, c
    call TipAddress
    inc l
    inc l                   ; T_WATER
    ld a, [hl]
    add a, DROP_WATER
    cp WATER_MAX + 1
    jr c, .store
    ld a, WATER_MAX
.store
    ld [hli], a
    ld [hl], 0              ; T_DRY: not dry any more
    QUEUE_SFX SFXB_SPLASH
    pop hl
    pop bc
    scf
    ret

; DropHitsBug: hl = a drop. If it hits a bug that's flying in or chewing, the
; bug is knocked off (and you get 10 points): returns carry set.
; Keeps hl, b and c.
DropHitsBug:
    push bc
    push hl
    ld a, [hli]
    add a, 4
    ld d, a                 ; d = the drop's middle, down
    ld a, [hl]
    add a, 4
    ld e, a                 ; e = the drop's middle, across
    ld c, 0                 ; c = which bug
.loop
    ld a, c
    ld hl, wBugY
    ADD_A_TO_HL
    ld a, [hl]              ; the bug's top on screen (0 = off screen)
    and a
    jr z, .next
    ld b, a
    ld a, d
    sub b
    cp 16
    jr nc, .next
    ld a, c
    call BugAddress
    ld a, [hl]
    cp BUG_FLY
    jr z, .checkX
    cp BUG_CHEW
    jr nz, .next
.checkX
    inc l                   ; B_X
    ld a, [hl]
    dec l
    ld b, a
    ld a, e
    sub b
    cp 16
    jr nc, .next
    ; Hit! Knock it off.
    ld [hl], BUG_FALL
    ld a, l
    add a, B_FALL
    ld l, a
    ld [hl], 0
    QUEUE_SFX2 SFX2B_SCARE
    ld a, 1
    call AddScore
    pop hl
    pop bc
    scf
    ret
.next
    inc c
    ld a, c
    cp MAX_BUGS
    jr nz, .loop
    pop hl
    pop bc
    and a                   ; carry clear: no hit
    ret

; -----------------------------------------------------------------------------
; Camera and drawing the world
; -----------------------------------------------------------------------------

; Times8: hl = a * 8.
Times8:
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ret

; RowToScreen: a = a world row. Returns a = that row's top on screen. Carry
; set if it isn't on screen (above it, or 144 or lower). Keeps bc and de.
RowToScreen:
    push de
    call Times8
    ld a, [wCamY]
    ld e, a
    ld a, [wCamY + 1]
    ld d, a
    ld a, l
    sub e
    ld l, a
    ld a, h
    sbc a, d
    pop de
    jr nz, .off             ; above the screen, or 256 or more below
    ld a, l
    cp 144
    ccf                     ; carry set if 144 or more
    ret
.off
    scf
    ret

; CameraTarget: bc = where the camera wants to be (world pixel at the top of
; the screen). It keeps the top of the plant about 80 pixels down the screen,
; but moves down a bit if the lowest bud would drop out of view, as long as the
; top stays at least 56 pixels down (below the rain cloud).
CameraTarget:
    ld a, [wTopRow]
    call Times8             ; hl = the top of the plant, in world pixels
    push hl
    ld de, -80
    add hl, de              ; carry set if it didn't go below 0
    jr c, .t1
    ld hl, 0
.t1
    ld b, h
    ld c, l                 ; bc = top of plant - 80
    push bc
    call LowestTipRow       ; a = the lowest growing bud's row (0 = none)
    pop bc
    and a
    jr z, .noLow
    call Times8
    ld de, -120
    add hl, de
    jr nc, .noLow           ; it's near the top of the world anyway
    ; bc = the bigger of bc and hl
    ld a, h
    cp b
    jr c, .noLow
    jr nz, .useLow
    ld a, l
    cp c
    jr c, .noLow
.useLow
    ld b, h
    ld c, l
.noLow
    pop hl
    ld de, -56
    add hl, de
    jr c, .t2
    ld hl, 0
.t2
    ; bc = the smaller of bc and hl (top of plant - 56)
    ld a, h
    cp b
    jr c, .useCap
    jr nz, .capOk
    ld a, l
    cp c
    jr nc, .capOk
.useCap
    ld b, h
    ld c, l
.capOk
    ; never past the bottom of the world
    ld a, b
    cp HIGH(CAM_MAX)
    jr c, .maxOk
    jr nz, .useMax
    ld a, c
    cp LOW(CAM_MAX)
    jr c, .maxOk
.useMax
    ld bc, CAM_MAX
.maxOk
    ret

; UpdateCamera: glide the camera toward its target, 1 pixel per frame (2 if
; it's far away), and mark the row that scrolls into view for drawing.
UpdateCamera:
    call CameraTarget
    ld a, [wCamY]
    ld l, a
    ld a, [wCamY + 1]
    ld h, a
    ; de = target - camera
    ld a, c
    sub l
    ld e, a
    ld a, b
    sbc a, h
    ld d, a
    jr c, .up               ; target is higher up (smaller)
    or e
    jr z, .moved            ; already there
    inc hl                  ; down 1...
    ld a, d
    and a
    jr nz, .down2
    ld a, e
    cp 16
    jr c, .moved
.down2
    inc hl                  ; ...or 2 when 16 or more away
    jr .moved
.up
    dec hl                  ; up 1...
    ld a, d
    inc a
    jr nz, .up2             ; 256 or more away
    ld a, e
    cp $F1                  ; -15 or closer
    jr nc, .moved
.up2
    dec hl                  ; ...or 2
.moved
    ld a, l
    ld [wCamY], a
    ld a, h
    ld [wCamY + 1], a
    ld b, h
    ld c, l
    call CamRowOf
    ld hl, wCamRow
    cp [hl]
    jr z, UpdateGroundY
    ld [hl], a
    ; A new row is scrolling in, at the top or the bottom: mark both edges.
    call MarkRowDirty
    add a, 17
    call MarkRowDirty
    ; fall through to UpdateGroundY

; UpdateGroundY: where the soil starts on screen (drops stop there), or the
; top of the score bar if the soil is lower than that.
UpdateGroundY:
    ld a, GROUND_ROW
    call RowToScreen
    jr c, .low
    cp PANEL_SHUT
    jr c, .store
.low
    ld a, PANEL_SHUT
.store
    ld [wGroundY], a
    ret

; CamRowOf: a = bc / 8 (the world row at the top of the screen).
CamRowOf:
    ld a, c
    srl b
    rra
    srl b
    rra
    srl b
    rra
    ret

; MarkRowDirty: world row a must be redrawn. Keeps every register.
MarkRowDirty:
    cp WORLD_ROWS
    ret nc
    push hl
    push af
    ld hl, wRowDirty
    ADD_A_TO_HL
    ld [hl], 1
    pop af
    pop hl
    ret

; PrepareRowJobs: pick up to two rows on screen that need drawing, for the
; next VBlank (see VBlankJobs in main.asm). Rows that are off screen wait
; until they scroll into view.
PrepareRowJobs:
    ld a, [wCamRow]
    ld c, a                 ; c = row to look at
    ld b, 19                ; the rows that can be on screen
.loop
    ld a, c
    cp WORLD_ROWS
    ret nc
    ld hl, wRowDirty
    ADD_A_TO_HL
    ld a, [hl]
    and a
    jr z, .next
    ld a, [wRowJobs]
    cp $FF
    jr z, .job0
    ld a, [wRowJobs + 1]
    cp $FF
    ret nz                  ; both jobs taken: the rest wait for next frame
    ld [hl], 0
    ld a, c
    ld [wRowJobs + 1], a
    jr .next
.job0
    ld [hl], 0
    ld a, c
    ld [wRowJobs], a
.next
    inc c
    dec b
    jr nz, .loop
    ret

; DrawWorldRow: copy world row a onto the background map, at map row a % 32.
; Only called when video memory is safe (VBlank or screen off).
DrawWorldRow:
    ld b, a
    ld c, 0
    call GridAddress
    ld d, h
    ld e, l                 ; de = the row in wGrid
    ld a, b
    and 31
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl              ; hl = map row * 32
    ld a, h
    add a, HIGH(SCRN0)
    ld h, a
    ld b, WORLD_COLS
.copy
    ld a, [de]
    inc de
    ld [hli], a
    dec b
    jr nz, .copy
    ret

; UpdateScreenSpots: where each growing bud and each bug is on screen this
; frame (so drops can hit them, and sprites can be drawn).
UpdateScreenSpots:
    ld de, wTipScreen
    ld hl, wTips
    ld b, MAX_TIPS
.tip
    push hl
    push bc
    ld bc, 0                ; b = X, c = Y (0 = not on screen)
    ld a, [hl]
    cp TIP_GROWING
    jr nz, .storeTip
    inc l
    ld a, [hl]              ; T_CELL
    call CellAddress
    ld a, [hli]             ; column
    add a, a
    add a, a
    add a, a
    ld b, a                 ; X = column * 8
    ld a, [hl]              ; row
    call RowToScreen
    jr c, .storeTip
    ld c, a
.storeTip
    ld a, c
    ld [de], a
    inc de
    ld a, b
    ld [de], a
    inc de
    pop bc
    pop hl
    ld a, l
    add a, TIP_SIZE
    ld l, a
    dec b
    jr nz, .tip

    ld de, wBugY
    ld hl, wBugs
    ld b, MAX_BUGS
.bug
    ld c, 0
    ld a, [hl]
    and a
    jr z, .storeBug         ; BUG_AWAY
    push hl
    inc l
    inc l
    ld a, [hl]              ; B_ROW
    call RowToScreen
    pop hl
    jr c, .storeBug
    sub 4                   ; the bug is 16 tall, centred on the row
    jr c, .storeBug
    jr z, .storeBug
    ld c, a
.storeBug
    ld a, c
    ld [de], a
    inc de
    ld a, l
    add a, BUG_SIZE
    ld l, a
    dec b
    jr nz, .bug
    ret

; -----------------------------------------------------------------------------
; The plant
; -----------------------------------------------------------------------------

; CellAddress: hl = wCells + a * 4 (piece a). Keeps bc and de.
CellAddress:
    push de
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    ld de, wCells
    add hl, de
    pop de
    ret

; GridAddress: hl = the spot in wGrid for row b, column c. Keeps bc and de.
GridAddress:
    push de
    ld l, b
    ld h, 0
    add hl, hl
    add hl, hl              ; row * 4
    ld d, h
    ld e, l
    add hl, hl
    add hl, hl              ; row * 16
    add hl, de              ; row * 20
    ld e, c
    ld d, 0
    add hl, de
    ld de, wGrid
    add hl, de
    pop de
    ret

; TipAddress / BugAddress: hl = tip a / bug a. Keep bc and de.
TipAddress:
    add a, a
    add a, a
    add a, a                ; 8 bytes each
    add a, LOW(wTips)
    ld l, a
    ld h, HIGH(wTips)       ; all tips are in one page (checked in main.asm)
    ret
BugAddress:
    add a, a
    add a, a
    add a, a
    add a, LOW(wBugs)
    ld l, a
    ld h, HIGH(wBugs)
    ret
    ASSERT TIP_SIZE == 8 && BUG_SIZE == 8

; AddCell: add a piece at row b, column c, grown from piece d, with joins e.
; Returns a = its number, or carry set if there's no room for more pieces.
AddCell:
    ld a, [wCellCount]
    cp MAX_CELLS
    jr nc, .full
    push af
    call CellAddress
    ld [hl], c
    inc hl
    ld [hl], b
    inc hl
    ld [hl], d
    inc hl
    ld [hl], e
    ld hl, wCellCount
    inc [hl]
    pop af
    and a                   ; carry clear
    ret
.full
    scf
    ret

; IsFree: carry set if the spot at row b, column c is inside the playing
; area (columns 1-18, rows 1 to just above the soil) and has no plant in it.
; Keeps bc and de.
IsFree:
    ld a, c
    dec a
    cp WORLD_COLS - 2
    jr nc, .no
    ld a, b
    dec a
    cp GROUND_ROW - 1
    jr nc, .no
    call GridAddress
    ld a, [hl]
    cp TILE_STEM            ; sky, a puff of cloud or the goal line: free
    jr nc, .no
    scf
    ret
.no
    and a                   ; carry clear
    ret

; TryDir: is the spot next to row b, column c, in direction d, free?
; Carry set if it is. The spot is left in wTmpRow / wTmpCol. Keeps bc and de.
TryDir:
    push bc
    ld a, d
    cp PLANT_UP
    jr nz, .notUp
    dec b
    jr .check
.notUp
    cp PLANT_LEFT
    jr nz, .right
    dec c
    jr .check
.right
    inc c
.check
    ld a, b
    ld [wTmpRow], a
    ld a, c
    ld [wTmpCol], a
    call IsFree
    pop bc
    ret

; Opposite: a = a join (PLANT_xxx). Returns the join on the other side.
Opposite:
    cp PLANT_UP
    jr nz, .notUp
    ld a, PLANT_DOWN
    ret
.notUp
    cp PLANT_DOWN
    jr nz, .notDown
    ld a, PLANT_UP
    ret
.notDown
    cp PLANT_LEFT
    ld a, PLANT_RIGHT
    ret z
    ld a, PLANT_LEFT
    ret

; FindTipOf: is there a bud (growing or wilted) on piece a? Carry set if so,
; with hl = that tip. Keeps bc and de.
FindTipOf:
    push bc
    ld c, a
    ld hl, wTips
    ld b, MAX_TIPS
.loop
    ld a, [hl]
    and a
    jr z, .next             ; TIP_NONE
    inc l
    ld a, [hl]              ; T_CELL
    dec l
    cp c
    jr z, .found
.next
    ld a, l
    add a, TIP_SIZE
    ld l, a
    dec b
    jr nz, .loop
    pop bc
    and a                   ; carry clear
    ret
.found
    pop bc
    scf
    ret

; FreeTip: a = a tip slot that can be used for a new bud: an empty one, or
; else a wilted one. Carry set if there are none.
FreeTip:
    ld c, TIP_NONE
    call .look
    ret nc
    ld c, TIP_WILTED
.look
    ld hl, wTips
    ld b, 0
.loop
    ld a, [hl]
    cp c
    jr z, .found
    ld a, l
    add a, TIP_SIZE
    ld l, a
    inc b
    ld a, b
    cp MAX_TIPS
    jr nz, .loop
    scf
    ret
.found
    ld a, b
    and a                   ; carry clear
    ret

; CountGrowing: a = how many buds are growing.
CountGrowing:
    ld hl, wTips
    ld bc, (MAX_TIPS << 8) | 0  ; b = tips to look at, c = count
.loop
    ld a, [hl]
    cp TIP_GROWING
    jr nz, .next
    inc c
.next
    ld a, l
    add a, TIP_SIZE
    ld l, a
    dec b
    jr nz, .loop
    ld a, c
    ret

; LowestTipRow: a = the row of the lowest growing bud (0 if none).
LowestTipRow:
    ld hl, wTips
    ld b, MAX_TIPS
    ld c, 0
.loop
    ld a, [hl]
    cp TIP_GROWING
    jr nz, .next
    push hl
    inc l
    ld a, [hl]              ; T_CELL
    call CellAddress
    inc hl
    ld a, [hl]              ; its row
    pop hl
    cp c
    jr c, .next
    ld c, a
.next
    ld a, l
    add a, TIP_SIZE
    ld l, a
    dec b
    jr nz, .loop
    ld a, c
    ret

; RenderCell: work out piece a's tile and put it in wGrid (drawn when its row
; is next drawn). A bud shows how it's doing (fine, thirsty or wilted) and
; which side it grew from; any other piece is a stem joining its neighbours,
; and every other stem piece has leaves. Keeps bc and de.
RenderCell:
    push bc
    push de
    ld e, a
    call CellAddress
    ld a, [hli]
    ld c, a                 ; c = column
    ld a, [hli]
    ld b, a                 ; b = row
    inc hl
    ld d, [hl]              ; d = joins
    ld a, e
    call FindTipOf
    jr nc, .stem
    ; --- A bud. Look: 2 wilted, 1 thirsty, 0 fine. ---
    ld a, [hl]
    ld e, 2
    cp TIP_WILTED
    jr z, .look
    inc l
    inc l                   ; T_WATER
    ld a, [hl]
    dec l
    dec l
    ld e, 1
    cp THIRSTY_AT
    jr c, .look
    ld e, 0
.look
    ld a, l
    add a, T_LOOK
    ld l, a
    ld [hl], e              ; remember how it's drawn
    ; Which side it grew from: 0 below, 1 left, 2 right.
    ld a, d
    ld d, 0
    bit 1, a                ; PLANT_DOWN
    jr nz, .join
    inc d
    bit 2, a                ; PLANT_LEFT
    jr nz, .join
    inc d
.join
    ld a, e
    add a, a
    add a, e                ; look * 3
    add a, d
    add a, TILE_BUD
    jr .store
.stem
    ld a, c
    add a, b                ; column + row
    and 1
    ld a, d
    jr nz, .plain
    add a, 16               ; the leafy version (every other piece)
.plain
    add a, TILE_STEM
.store
    ld e, a
    call GridAddress
    ld [hl], e
    ld a, b
    call MarkRowDirty
    pop de
    pop bc
    ret

; UpdateTips: drying, wilting and growing, once per frame. Then: has the
; plant reached the goal, or has every bud wilted?
UpdateTips:
    ; Is it time for the buds to dry a little? (Twice as often in the sun.)
    ld a, [wStageDry]
    ld b, a
    ld a, [wSunOut]
    and a
    jr z, .noSun
    srl b
.noSun
    ld hl, wDryTick
    inc [hl]
    ld a, [hl]
    cp b
    ld a, 0
    jr c, .noDry
    ld [hl], a              ; restart the count...
    inc a                   ; ...and dry this frame
.noDry
    ld [wDryNow], a

    xor a
    ld [wTipIndex], a
.tip
    call TipAddress
    ld a, [hl]
    cp TIP_GROWING
    jr nz, .next
    inc l
    inc l                   ; T_WATER
    ld a, [wDryNow]
    and a
    jr z, .wet
    ld a, [hl]
    and a
    jr z, .wet
    dec [hl]
.wet
    ld a, [hl]
    inc l                   ; T_DRY
    and a
    jr nz, .hasWater
    ; --- No water at all: wilts if it stays that way. ---
    inc [hl]
    ld a, [hl]
    cp WILT_TIME
    jr c, .look
    ld a, l
    sub T_DRY
    ld l, a
    ld [hl], TIP_WILTED
    QUEUE_SFX SFXB_WILT
    inc l
    ld a, [hl]              ; T_CELL
    call RenderCell
    jr .next
.hasWater
    ld [hl], 0              ; any water resets the dry timer
    dec l                   ; T_WATER
    cp GROW_AT
    jr c, .look
    sub GROW_COST           ; enough water: grow one piece
    ld [hl], a
    call GrowTip
.look
    ; Redraw the bud if it changed between fine and thirsty.
    ld a, [wTipIndex]
    call TipAddress
    ld a, [hl]
    cp TIP_GROWING
    jr nz, .next            ; it got stuck while growing (already redrawn)
    inc l
    ld c, [hl]              ; c = its piece
    inc l
    ld a, [hl]              ; water
    ld b, 1
    cp THIRSTY_AT
    jr c, .gotLook
    ld b, 0
.gotLook
    ld a, l
    add a, T_LOOK - T_WATER
    ld l, a
    ld a, [hl]
    cp b
    jr z, .next
    ld a, c
    call RenderCell
.next
    ld a, [wTipIndex]
    inc a
    ld [wTipIndex], a
    cp MAX_TIPS
    jr nz, .tip

    ; Tall enough? The stage is cleared.
    ld a, [wTarget]
    ld b, a
    ld a, [wHeight]
    cp b
    jr c, .notYet
    ld a, 1
    jp FinishRound
.notYet
    ; Any bud still growing? If not, the stage is lost.
    call CountGrowing
    and a
    ret nz
    jp FinishRound          ; a = 0: not cleared

; GrowTip: bud wTipIndex has enough water: grow one piece. Usually straight
; up; now and then it WANDERS left or right for a few pieces (how often and
; how far depends on the stage), so you have to follow it with the cloud.
; The plant never splits: there's only ever one bud. If there's no room
; anywhere, the bud is stuck (counts as wilted).
GrowTip:
    ld a, [wTipIndex]
    call TipAddress
    inc l
    ld a, [hl]              ; T_CELL
    ld [wTmpCell], a
    call CellAddress
    ld a, [hli]
    ld c, a                 ; c = column
    ld b, [hl]              ; b = row
    ; Which way?
    ld a, [wTipIndex]
    call TipAddress
    ld a, l
    add a, T_STEPS
    ld l, a
    ld a, [hl]
    and a
    jr z, .choose
    dec [hl]                ; still wandering sideways
    dec l                   ; T_SIDE
    ld d, [hl]
    jr .try
.choose
    ld d, PLANT_UP
    ld a, [wHeight]
    cp 4
    jr c, .try              ; a young plant always grows straight up
    call NextRandom
    ld e, a
    and 15
    ld a, [wWanderOdds]
    ld h, a
    ld a, e
    and 15
    cp h
    jr nc, .try             ; most of the time: up
    ; Wander! Away from a nearby edge, otherwise left or right at random.
    ld d, PLANT_RIGHT
    ld a, c
    cp 4
    jr c, .wander           ; near the left edge: go right
    ld d, PLANT_LEFT
    cp WORLD_COLS - 4
    jr nc, .wander          ; near the right edge: go left
    bit 4, e
    jr z, .wander
    ld d, PLANT_RIGHT
.wander
    ; How many more sideways pieces after this one: 0 up to wWanderLen.
    ld a, e
    swap a
    and 3
    ld h, a
    ld a, [wWanderLen]
    cp h
    jr c, .steps            ; random number too big: use the stage's longest
    ld a, h
.steps
    push de
    push af
    ld a, [wTipIndex]
    call TipAddress
    ld a, l
    add a, T_SIDE
    ld l, a
    ld [hl], d              ; T_SIDE
    inc l
    pop af
    ld [hl], a              ; T_STEPS
    pop de
    QUEUE_SFX SFXB_SPROUT   ; a little tune: "it's heading sideways!"
.try
    call TryDir
    jr c, .grow
    ld d, PLANT_UP
    call TryDir
    jr c, .grow
    ld d, PLANT_LEFT
    call TryDir
    jr c, .grow
    ld d, PLANT_RIGHT
    call TryDir
    jr c, .grow
.stuck
    ld a, [wTipIndex]
    call TipAddress
    ld [hl], TIP_WILTED
    ld a, [wTmpCell]
    jp RenderCell
.grow
    ld a, d
    ld [wTmpDir], a
    call Opposite
    ld e, a                 ; the new piece joins back the other way
    ld a, [wTmpRow]
    ld b, a
    ld a, [wTmpCol]
    ld c, a
    ld a, [wTmpCell]
    ld d, a
    call AddCell
    jr c, .stuck            ; no room for more pieces
    ld [wTmpNew], a
    ; The bud moves on to the new piece.
    ld e, a
    ld a, [wTipIndex]
    call TipAddress
    inc l
    ld [hl], e              ; T_CELL
    ld a, l
    add a, T_SINCE - T_CELL
    ld l, a
    inc [hl]
    ; The old piece joins the new one.
    ld a, [wTmpCell]
    call CellAddress
    inc hl
    inc hl
    inc hl                  ; C_JOINS
    ld a, [wTmpDir]
    or [hl]
    ld [hl], a
    ld a, [wTmpCell]
    call RenderCell
    ld a, [wTmpNew]
    call RenderCell
    ; Taller than before?
    ld a, [wTmpRow]
    ld b, a
    ld a, [wTopRow]
    cp b
    jr c, .notTaller
    jr z, .notTaller
    ld a, b
    ld [wTopRow], a
    ld a, GROUND_ROW
    sub b
    ld [wHeight], a
.notTaller
    QUEUE_SFX2 SFX2B_MENU
    ld a, 1                 ; 10 points a piece
    call AddScore
    ret

; CutPlant: a bug bit through piece a. That piece and everything that grew
; from it falls off: gone from the map, buds on it lost, points taken away.
; The piece it grew from (the stump) becomes a new bud if nothing else grows
; from it.
CutPlant:
    ld [wTmpCell], a
    ; 1. Which pieces fall? wGone[i] = 1 for each. A piece falls if its parent
    ;    falls, and parents always come first in the list, so one pass will do.
    ld hl, wGone
    ld bc, MAX_CELLS
    xor a
    call MemFill
    ld a, [wTmpCell]
    ld hl, wGone
    ADD_A_TO_HL
    ld [hl], 1
    ld a, [wTmpCell]
    inc a
    ld e, a                 ; e = piece to look at
.mark
    ld a, [wCellCount]
    cp e
    jr z, .marked
    jr c, .marked
    ld a, e
    call CellAddress
    inc hl
    inc hl
    ld a, [hl]              ; its parent
    ld hl, wGone
    ADD_A_TO_HL
    ld b, [hl]
    ld a, e
    ld hl, wGone
    ADD_A_TO_HL
    ld [hl], b
    inc e
    jr .mark
.marked
    ; 2. The stump no longer joins the bitten piece.
    ld a, [wTmpCell]
    call CellAddress
    ld a, [hli]
    ld c, a                 ; c = bitten piece's column
    ld a, [hli]
    ld b, a                 ; b = its row
    ld a, [hl]
    ld [wTmpNew], a         ; the stump
    call CellAddress
    ld a, [hli]
    ld d, a                 ; d = stump's column
    ld a, [hli]
    ld e, a                 ; e = stump's row
    inc hl                  ; C_JOINS
    ld a, b
    cp e
    ld a, ~PLANT_UP & $0F   ; the bitten piece was above the stump...
    jr c, .unjoin
    ld a, c
    cp d
    ld a, ~PLANT_LEFT & $0F ; ...left of it...
    jr c, .unjoin
    ld a, ~PLANT_RIGHT & $0F ; ...or right of it
.unjoin
    and [hl]
    ld [hl], a
    ; 3. Take the fallen pieces off the map; a few tumble down as sprites.
    xor a
    ld [wTmpCount], a
    ld e, 0
.remove
    ld a, [wCellCount]
    cp e
    jr z, .removed
    ld a, e
    ld hl, wGone
    ADD_A_TO_HL
    ld a, [hl]
    and a
    jr z, .nextRemove
    ld a, e
    call CellAddress
    ld a, [hli]
    ld c, a
    ld b, [hl]
    call GridAddress
    call BackdropTile       ; the sky (or cloud, star, goal line) again
    ld [hl], a
    ld a, b
    call MarkRowDirty
    call SpawnPiece
    ld hl, wTmpCount
    inc [hl]
.nextRemove
    inc e
    jr .remove
.removed
    ; 4. Buds on fallen pieces are lost.
    ld hl, wTips
    ld b, MAX_TIPS
.tips
    ld a, [hl]
    and a
    jr z, .nextTip
    inc l
    ld a, [hl]              ; T_CELL
    dec l
    push hl
    ld hl, wGone
    ADD_A_TO_HL
    ld a, [hl]
    pop hl
    and a
    jr z, .nextTip
    ld [hl], TIP_NONE
.nextTip
    ld a, l
    add a, TIP_SIZE
    ld l, a
    dec b
    jr nz, .tips
    ; 5. Close the gaps in the list. Each piece that stays moves down to its
    ;    new number d; wGone[old number] becomes the new number ($FF: fell).
    ld de, 0                ; d = new number, e = old number
.pack
    ld a, [wCellCount]
    cp e
    jr z, .packed
    ld a, e
    ld hl, wGone
    ADD_A_TO_HL
    ld a, [hl]
    and a
    jr z, .keep
    ld [hl], $FF
    jr .nextPack
.keep
    ld [hl], d
    push de
    ld a, d
    call CellAddress
    ld b, h
    ld c, l                 ; bc = where it goes
    ld a, e
    call CellAddress        ; hl = where it is now
    ld a, [hli]
    ld [bc], a              ; column
    inc bc
    ld a, [hli]
    ld [bc], a              ; row
    inc bc
    ld a, [hli]             ; parent: use its new number
    cp $FF
    jr z, .root
    push hl
    ld hl, wGone
    ADD_A_TO_HL
    ld a, [hl]
    pop hl
.root
    ld [bc], a
    inc bc
    ld a, [hl]
    ld [bc], a              ; joins
    pop de
    inc d
.nextPack
    inc e
    jr .pack
.packed
    ld a, d
    ld [wCellCount], a
    ; 6. Buds and bugs use the new numbers too.
    ld hl, wTips
    ld b, MAX_TIPS
.renumberTip
    ld a, [hl]
    and a
    jr z, .nextRenumber
    inc l
    ld a, [hl]
    push hl
    ld hl, wGone
    ADD_A_TO_HL
    ld a, [hl]
    pop hl
    ld [hl], a
    dec l
.nextRenumber
    ld a, l
    add a, TIP_SIZE
    ld l, a
    dec b
    jr nz, .renumberTip
    ld hl, wBugs
    ld b, MAX_BUGS
.renumberBug
    ld a, [hl]
    cp BUG_FLY
    jr z, .bugWants
    cp BUG_CHEW
    jr nz, .nextBug
.bugWants
    ld a, l
    add a, B_CELL
    ld l, a
    ld a, [hl]
    push hl
    ld hl, wGone
    ADD_A_TO_HL
    ld a, [hl]
    pop hl
    ld [hl], a
    ld c, a
    ld a, l
    sub B_CELL
    ld l, a
    ld a, c
    cp $FF
    jr nz, .nextBug
    ld [hl], BUG_LEAVE      ; its piece fell: nothing left to chew
.nextBug
    ld a, l
    add a, BUG_SIZE
    ld l, a
    dec b
    jr nz, .renumberBug
    ; 7. The stump: if nothing grows from it any more, it's a new bud.
    ld a, [wTmpNew]
    ld hl, wGone
    ADD_A_TO_HL
    ld a, [hl]
    ld [wTmpNew], a         ; the stump's new number
    call CellAddress
    inc hl
    inc hl
    inc hl
    ld a, [hl]              ; its joins
    ld b, a
    dec a
    and b                   ; 0 if only one join is left (one bit set)
    jr nz, .notStump
    ld a, [wTmpNew]
    call FindTipOf
    jr c, .notStump         ; already has a bud
    call FreeTip
    jr c, .notStump         ; no tip slot free
    call TipAddress
    ld [hl], TIP_GROWING
    inc l
    ld a, [wTmpNew]
    ld [hli], a             ; T_CELL
    ld [hl], START_WATER
    inc l
    xor a
    ld [hli], a             ; T_DRY
    ld [hli], a             ; T_SIDE
    ld [hli], a             ; T_STEPS
    ld [hli], a             ; T_SINCE
    ld [hl], a              ; T_LOOK
.notStump
    ld a, [wTmpNew]
    call RenderCell
    ; 8. New height; the fallen pieces cost their points.
    call FindTopRow
    ld a, [wTmpCount]
    ld b, a
    ld a, [wLost]
    add a, b
    jr nc, .lost
    ld a, 255
.lost
    ld [wLost], a
    ld a, [wTmpCount]
    call SubScore
    QUEUE_SFX2 SFX2B_SNAP
    ret

; FindTopRow: the plant's highest row and its height, from the list of pieces.
FindTopRow:
    ld a, [wCellCount]
    ld b, a
    ld c, ROOT_ROW
    ld hl, wCells + C_ROW
.loop
    ld a, [hl]
    cp c
    jr nc, .next
    ld c, a
.next
    inc hl
    inc hl
    inc hl
    inc hl
    dec b
    jr nz, .loop
    ld a, c
    ld [wTopRow], a
    ld a, GROUND_ROW
    sub c
    ld [wHeight], a
    jp BuildHud

; SpawnPiece: a falling piece of plant (sprite) from row b, column c, if it's
; on screen and a sprite slot is free. Keeps bc and de.
SpawnPiece:
    push bc
    push de
    ld a, b
    call RowToScreen
    jr c, .done
    and a
    jr nz, .y
    inc a                   ; Y = 0 would mean "unused"
.y
    ld d, a
    ld hl, wPieces
    ld b, MAX_PIECES
.find
    ld a, [hl]
    and a
    jr z, .found
    inc hl
    inc hl
    inc hl
    dec b
    jr nz, .find
    jr .done
.found
    ld [hl], d              ; Y
    inc hl
    ld a, c
    add a, a
    add a, a
    add a, a
    ld [hli], a             ; X = column * 8
    ld [hl], 8              ; speed: starts very slow
.done
    pop de
    pop bc
    ret

; MovePieces: falling pieces speed up as they fall and sway a little.
MovePieces:
    ld hl, wPieces
    ld b, MAX_PIECES
.loop
    ld a, [hl]
    and a
    jr z, .next
    push hl
    inc hl
    inc hl                  ; speed
    ld a, [hl]
    cp 48
    jr nc, .fast
    inc a
    ld [hl], a
.fast
    swap a
    and $0F                 ; whole pixels this frame
    ld c, a
    pop hl
    ld a, [hl]
    add a, c
    cp PANEL_SHUT
    jr c, .store
    xor a                   ; reached the bottom: gone
.store
    ld [hl], a
    ld a, [wFrameCount]
    and 7
    jr nz, .next
    inc hl                  ; sway: right for 8 frames, then left
    ld a, [wFrameCount]
    bit 3, a
    ld a, [hl]
    jr z, .swayRight
    dec a
    dec a
.swayRight
    inc a
    ld [hl], a
    dec hl
.next
    inc hl
    inc hl
    inc hl
    dec b
    jr nz, .loop
    ret

; -----------------------------------------------------------------------------
; Bugs
; -----------------------------------------------------------------------------

; UpdateBugs: bugs pick a piece of stem on screen, fly in, and chew. Bug 2
; only comes out in "swarm" stages. Everything moves every other frame.
UpdateBugs:
    ld a, [wStageFlags]
    bit TWISTB_BUGS, a
    ret z
    ld a, [wFrameCount]
    rra
    ret c
    xor a
    ld [wBugIndex], a
    call UpdateOneBug
    ld a, [wStageFlags]
    bit TWISTB_SWARM, a
    ret z
    ld a, 1
    ld [wBugIndex], a
    ; fall through to UpdateOneBug

UpdateOneBug:
    ld a, [wBugIndex]
    call BugAddress
    ld a, [hl]
    and a
    jr z, .away
    cp BUG_FLY
    jr z, .fly
    cp BUG_CHEW
    jr z, .chew
    cp BUG_LEAVE
    jr z, .leave
    ; --- Splashed: tumble down off the screen. ---
    ld a, l
    add a, B_FALL
    ld l, a
    ld a, [hl]
    add a, 3
    ld [hl], a
    cp 144
    ret c
    ld a, l
    sub B_FALL
    ld l, a
    jp BugGone

    ; --- Away: wait, then pick a piece of stem. ---
.away
    ld a, l
    add a, B_TIMER
    ld l, a
    dec [hl]
    ret nz
    ld a, l
    sub B_TIMER
    ld l, a
    jp PickBugTarget

    ; --- Flying in. ---
.fly
    inc l                   ; B_X
    ld b, [hl]
    ld a, l
    add a, B_GOALX - B_X
    ld l, a
    ld c, [hl]
    ld a, l
    sub B_GOALX - B_X
    ld l, a
    ld a, b
    cp c
    jr z, .arrived
    jr c, .flyRight
    dec [hl]
    ld b, 1                 ; facing left
    jr .face
.flyRight
    inc [hl]
    ld b, 0                 ; facing right
.face
    ld a, l
    add a, B_DIR - B_X
    ld l, a
    ld [hl], b
    ret
.arrived
    dec l
    ld [hl], BUG_CHEW
    ld a, l
    add a, B_TIMER
    ld l, a
    ld [hl], CHEW_TIME
    ret

    ; --- Chewing: when the time runs out, the stem breaks. ---
.chew
    ld a, l
    add a, B_TIMER
    ld l, a
    dec [hl]
    ret nz
    ld a, l
    sub B_TIMER
    ld l, a
    ld [hl], BUG_LEAVE
    ld a, l
    add a, B_CELL
    ld l, a
    ld a, [hl]
    jp CutPlant

    ; --- Leaving: fly off the nearest edge. ---
.leave
    inc l                   ; B_X
    ld a, [hl]
    cp BUG_RIGHT_X / 2
    jr c, .leaveLeft
    add a, 2
    ld [hl], a
    ld b, 0
    cp BUG_RIGHT_X
    jr c, .face
    dec l
    jr BugGone
.leaveLeft
    sub 2
    jr c, .goneLeft
    ld [hl], a
    ld b, 1
    jr .face
.goneLeft
    dec l
    ; fall through to BugGone

; BugGone: hl = a bug. It's off the screen: wait 5 to 7 seconds for the next.
BugGone:
    ld [hl], BUG_AWAY
    ld a, l
    add a, B_TIMER
    ld l, a
    call NextRandom
    and 63
    add a, BUG_WAIT
    ld [hl], a
    ret

; PickBugTarget: hl = a bug. Pick a piece of stem on screen (not the seed or
; the piece just above it, and not one the other bug wants), and fly in to it
; from a random side. If none turns up in 8 tries, look again in a second.
PickBugTarget:
    push hl
    ld d, 8                 ; tries
.try
    call NextRandom
    ld e, a
    ld a, [wCellCount]
    ld c, a
    ld a, e
.mod                        ; a = random number % number of pieces
    cp c
    jr c, .gotPiece
    sub c
    jr .mod
.gotPiece
    cp 2
    jr c, .nextTry
    ld e, a                 ; e = the piece
    call BugWants
    jr c, .nextTry
    ld a, e
    call CellAddress
    ld a, [hli]
    ld c, a                 ; c = column
    ld b, [hl]              ; b = row
    ld a, b
    call RowToScreen
    jr c, .nextTry
    cp 32
    jr c, .nextTry          ; too close to the top
    cp 112
    jr c, .picked
.nextTry
    dec d
    jr nz, .try
    pop hl
    ld a, l
    add a, B_TIMER
    ld l, a
    ld [hl], 30
    ret
.picked
    pop hl
    ld [hl], BUG_FLY
    inc l                   ; B_X
    call NextRandom
    and 1
    jr z, .fromLeft
    ld [hl], BUG_RIGHT_X
    ld d, 1                 ; facing left
    jr .side
.fromLeft
    ld [hl], 0
    ld d, 0                 ; facing right
.side
    inc l
    ld [hl], b              ; B_ROW
    inc l
    ld [hl], e              ; B_CELL
    inc l
    inc l
    ld [hl], d              ; B_DIR
    inc l
    ld [hl], 0              ; B_FALL
    inc l
    ld a, c
    add a, a
    add a, a
    add a, a
    sub 4
    ld [hl], a              ; B_GOALX: centred on the piece
    QUEUE_SFX2 SFX2B_CAW
    ret
    ASSERT B_X == 1 && B_ROW == 2 && B_CELL == 3 && B_DIR == 5 && B_FALL == 6 && B_GOALX == 7

; BugWants: carry set if a bug is flying to or chewing piece a. Keeps bc, de.
BugWants:
    push bc
    ld c, a
    ld hl, wBugs
    ld b, MAX_BUGS
.loop
    ld a, [hl]
    cp BUG_FLY
    jr z, .check
    cp BUG_CHEW
    jr nz, .next
.check
    push hl
    ld a, l
    add a, B_CELL
    ld l, a
    ld a, [hl]
    pop hl
    cp c
    jr z, .yes
.next
    ld a, l
    add a, BUG_SIZE
    ld l, a
    dec b
    jr nz, .loop
    pop bc
    and a                   ; carry clear
    ret
.yes
    pop bc
    scf
    ret

; -----------------------------------------------------------------------------
; Twists: sun and wind
; -----------------------------------------------------------------------------

; UpdateSun: the sun comes out and goes away every 5 seconds.
UpdateSun:
    ld a, [wStageFlags]
    bit TWISTB_SUN, a
    ret z
    ld a, [wFrameCount]
    rra
    ret c                   ; only every other frame
    ld hl, wSunTimer
    dec [hl]
    ret nz
    ld [hl], SUN_TIME
    ld a, [wSunOut]
    xor 1
    ld [wSunOut], a
    ret

; UpdateWind: every 4 seconds the wind picks a direction: left or right.
UpdateWind:
    ld a, [wStageFlags]
    bit TWISTB_WIND, a
    ret z
    ld a, [wFrameCount]
    rra
    ret c                   ; only every other frame
    ld hl, wWindTimer
    dec [hl]
    ret nz
    ld [hl], WIND_TIME
    call NextRandom
    and 1
    ld a, 1                 ; 0: blowing right
    ld b, TILE_ARROW_R
    jr z, .set
    ld a, $FF               ; 1: blowing left (-1)
    ld b, TILE_ARROW_L
.set
    ld [wWind], a
    ld a, b
    ld [wHudWind], a
    ret

; -----------------------------------------------------------------------------
; End of a round
; -----------------------------------------------------------------------------

; FinishRound: a = 1 if the plant reached the goal, 0 if every bud wilted.
FinishRound:
    ld [wResult], a
    ld a, 1
    ld [wGameOver], a
    call StopMusic
    xor a
    ld [wBugs + B_STATE], a ; the bugs go home
    ld [wBugs + BUG_SIZE + B_STATE], a
    ld [wBugY], a
    ld [wBugY + 1], a
    ld [wMoistureView], a
    ld a, [wResult]
    and a
    jr z, .failed
    ld a, [wKipStage]
    and a
    jr z, .cleared
    ; Kip's stage: the top of the stalk becomes Kip's corn!
    call PutEarOnTop
    call BigClear
    QUEUE_SFX2 SFX2B_KIP
    ld de, TextKipReady
    jr .show
.cleared
    ld a, [wLost]
    and a
    ld de, TextStageClear
    jr nz, .show
    ld a, 5                 ; no bites at all: 50 bonus points
    call AddScore
    call BigClear
    ld de, TextNoBites
    jr .show
.failed
    ld a, [wMode]
    and a
    ld de, TextTryAgain     ; Story: try the stage again
    jr z, .show
    ld de, TextGameOver     ; Endless: the run is over
.show
    call SetMessage
    ld de, TextPressStart12
    call SetMessage2
    call OpenPanel
    QUEUE_SFX SFXB_RESULT
    ret

; PutEarOnTop: the highest piece of the plant turns into Kip's corn.
PutEarOnTop:
    ld a, [wCellCount]
    ld b, a
    ld hl, wCells
    ld a, [wTopRow]
    ld d, a
.find
    inc hl
    ld a, [hld]             ; this piece's row
    cp d
    jr z, .found
    inc hl
    inc hl
    inc hl
    inc hl
    dec b
    jr nz, .find
    ret
.found
    ld c, [hl]              ; column
    ld b, d                 ; row
    call GridAddress
    ld [hl], TILE_EAR
    ld a, b
    call MarkRowDirty
    ; Remember where it is on screen, so Kip can pop out of it.
    ld a, c
    add a, a
    add a, a
    add a, a
    ld [wEarX], a
    ld a, b
    call RowToScreen
    ret c
    ld [wEarY], a
    ret

; DrawKipOnCorn: after Kip's stage, Kip bobs on top of his corn (sprite slots
; 12-15, which the bugs have left free).
DrawKipOnCorn:
    ld a, [wEarY]
    cp 18
    ret c                   ; no corn (or too near the top to show Kip)
    sub 16                  ; Kip stands on the ear...
    ld b, a
    ld a, [wFrameCount]
    and %00010000           ; ...and bobs up 2 pixels every 16 frames
    jr z, .still
    dec b
    dec b
.still
    ld a, [wEarX]
    sub 4                   ; Kip is 16 wide, the ear 8: centre him
    ld c, a
    ld d, TILE_KIP
    ld e, 0
    ld hl, ShadowOAM + SLOT_BUGS * 4
    jp Draw16x16

; BigClear: a big clear (no bites, or Kip's corn): the screen shakes and a
; bigger fanfare plays instead of the usual "cleared" tune.
BigClear:
    ld a, SHAKE_TIME
    ld [wShake], a
    QUEUE_SFX2 SFX2B_BIG
    ret

; -----------------------------------------------------------------------------
; Sprites
; -----------------------------------------------------------------------------

; DrawPlaySprites: cloud (slots 0-5), drops (6-13), bugs (14-21), falling
; pieces (22-25), tip view gauges (26-29), sun (30-33), wind arrows (34-35).
DrawPlaySprites:
    ; Tired cloud uses the pale palette (sprite palette 1).
    ld e, 0
    ld a, [wTiredTimer]
    and a
    jr z, .normal
    ld e, OAMF_PAL1
.normal
    ld a, [wCloudY]
    ld b, a
    ld a, [wCloudX]
    ld c, a
    ld d, TILE_CLOUD
    ld hl, ShadowOAM + SLOT_MAIN * 4
    call Draw24x16          ; 24 wide: 6 sprites

    ; Drops: hl now points at slot 6.
    ld de, wDrops
    ld b, MAX_DROPS
.drop
    ld a, [de]              ; Y (0 = unused)
    and a
    jr z, .hidden
    add a, 16               ; sprite table stores Y + 16
    ld [hli], a
    inc de
    ld a, [de]              ; X
    add a, 8                ; ...and X + 8
    ld [hli], a
    inc de
    ld a, TILE_DROP
    ld [hli], a
    xor a
    ld [hli], a
    jr .nextDrop
.hidden
    xor a                   ; Y = 0 puts the sprite off-screen
    ld [hli], a
    ld [hli], a
    ld [hli], a
    ld [hli], a
    inc de
    inc de
.nextDrop
    dec b
    jr nz, .drop

    ; Bugs: hl now points at slot 12.
    ld c, 0
.bug
    push bc
    push hl
    ld a, c
    ld hl, wBugY
    ADD_A_TO_HL
    ld b, [hl]              ; b = its top on screen (0 = off screen)
    ld a, c
    call BugAddress
    ld a, b
    and a
    jr z, .hideBug
    ld a, [hl]
    and a
    jr z, .hideBug          ; away
    cp BUG_FALL
    jr nz, .notFalling
    ld a, l
    add a, B_FALL
    ld l, a
    ld a, b
    add a, [hl]
    jr c, .hideBug
    ld b, a
    ld a, l
    sub B_FALL
    ld l, a
.notFalling
    ld a, b
    cp PANEL_SHUT - 8
    jr nc, .hideBug         ; behind the score bar
    inc l
    ld c, [hl]              ; c = X
    ld a, l
    add a, B_DIR - B_X
    ld l, a
    ld d, TILE_BUG          ; wings buzz: new picture every 4 frames
    ld a, [wFrameCount]
    and 4
    jr z, .wings
    ld d, TILE_BUG + 4
.wings
    ld a, [hl]              ; B_DIR
    pop hl
    and a
    ld e, 0
    jr nz, .flip
    call Draw16x16          ; facing right (as drawn)
    jr .nextBug
.flip
    ld e, OAMF_XFLIP
    call Draw16x16Flip      ; facing left: mirrored
    jr .nextBug
.hideBug
    pop hl
    ld b, 4
    call HideSprites
.nextBug
    pop bc
    inc c
    ld a, c
    cp MAX_BUGS
    jr nz, .bug

    ; Falling pieces: hl now points at slot 20.
    ld de, wPieces
    ld b, MAX_PIECES
.piece
    ld a, [de]
    and a
    jr z, .hidePiece
    add a, 16
    ld [hli], a
    inc de
    ld a, [de]
    add a, 8
    ld [hli], a
    inc de
    inc de
    ld a, TILE_PIECE
    ld [hli], a
    xor a
    ld [hli], a
    jr .nextPiece
.hidePiece
    xor a
    ld [hli], a
    ld [hli], a
    ld [hli], a
    ld [hli], a
    inc de
    inc de
    inc de
.nextPiece
    dec b
    jr nz, .piece

    ; Tip view: a little water gauge just right of each growing bud (slot 24).
    ld de, wTipScreen
    ld c, 0
.gauge
    ld a, [wMoistureView]
    and a
    jr z, .hideGauge
    ld a, [de]              ; bud's Y (0 = not on screen)
    and a
    jr z, .hideGauge
    cp PANEL_SHUT - 8
    jr nc, .hideGauge
    add a, 16
    ld [hli], a
    inc de
    ld a, [de]              ; bud's X
    dec de
    add a, 8 + 8            ; one tile to the right (+ 8 for the sprite table)
    ld [hli], a
    push hl
    ld a, c
    call TipAddress
    inc l
    inc l
    ld a, [hl]              ; water 0-63...
    pop hl
    srl a
    srl a
    srl a                   ; ...shown as level 0-7
    add a, TILE_GAUGE
    ld [hli], a
    xor a
    ld [hli], a
    jr .nextGauge
.hideGauge
    xor a
    ld [hli], a
    ld [hli], a
    ld [hli], a
    ld [hli], a
.nextGauge
    inc de
    inc de
    inc c
    ld a, c
    cp MAX_TIPS
    jr nz, .gauge

    ; The sun, top-right (slot 28).
    ld a, [wSunOut]
    and a
    jr z, .noSun
    ld bc, (2 << 8) | 142   ; b = top 2, c = left 142
    ld d, TILE_SUN
    ld e, 0
    call Draw16x16
    jr .wind
.noSun
    ld b, 4
    call HideSprites
.wind
    ; Wind arrows, top-left (slot 32).
    ld a, [wHudWind]
    and a
    jr z, .noWind
    ld d, a
    ld a, 2 + 16
    ld [hli], a
    ld a, 2 + 8
    ld [hli], a
    ld [hl], d
    inc hl
    ld [hl], 0
    inc hl
    ld a, 2 + 16
    ld [hli], a
    ld a, 10 + 8
    ld [hli], a
    ld [hl], d
    inc hl
    ld [hl], 0
    ret
.noWind
    ld b, 2
    jp HideSprites
