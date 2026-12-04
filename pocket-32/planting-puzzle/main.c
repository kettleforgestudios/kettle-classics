// Planting Puzzle for Pocket 32 (alpha 1).
//
// The same one-room puzzle as the Pocket Color version, rebuilt for the bigger system:
// Kip picks up a seed, pulls a leaf bridge across the ditch, crosses, and plants the
// seed in the soil on the far bank. A flower blooms when it's done.
//
// Controls (every button on the system does something):
//   D-pad   walk                     A       pick up / plant the seed
//   B       pull the leaf bridge     L       hold to "look": a sparkle shows the next goal
//   R       hold to hurry            Select  hints on/off       Start  reset the room
//
// Pocket 32 showcase in this chapter: the ditch water ripples by rotating palette
// colours, and Kip's shadow is drawn half see-through with the colour blending unit.
//
// Screen layers (kept apart for Kernelcade's 2.5D view):
//   BG0  text bands at the top and bottom (front)
//   BG1  the room: grass, ditch, bridge, soil (the playable ground)
//   OBJ  Kip, his shadow, the seed and the sparkle (actors, on top of the ground)

typedef unsigned char u8;
typedef unsigned short u16;
typedef unsigned int u32;
typedef signed int s32;

#include "art.h"

// ---------------------------------------------------------------------------
// Hardware registers. "volatile" tells the compiler every read and write really
// has to happen, because the hardware is on the other end.
#define REG16(a) (*(volatile u16 *)(a))
#define REG_DISPCNT   REG16(0x04000000)  // display mode and which layers are on
#define REG_VCOUNT    REG16(0x04000006)  // the line being drawn right now (0-227)
#define REG_BG0CNT    REG16(0x04000008)
#define REG_BG1CNT    REG16(0x0400000A)
#define REG_BG0VOFS   REG16(0x04000012)
#define REG_BLDCNT    REG16(0x04000050)  // colour blending: which layers mix
#define REG_BLDALPHA  REG16(0x04000052)  // colour blending: how much of each
#define REG_SOUND1CNT_L REG16(0x04000060)
#define REG_SOUND1CNT_H REG16(0x04000062)
#define REG_SOUND1CNT_X REG16(0x04000064)
#define REG_SOUNDCNT_L  REG16(0x04000080)
#define REG_SOUNDCNT_H  REG16(0x04000082)
#define REG_SOUNDCNT_X  REG16(0x04000084)
#define REG_KEYINPUT  REG16(0x04000130)  // buttons: a bit is 0 while the button is held

#define BG_PAL   ((volatile u16 *)0x05000000)
#define OBJ_PAL  ((volatile u16 *)0x05000200)
#define VRAM32   ((volatile u32 *)0x06000000)  // background tiles (char block 0)
#define MAP_TEXT ((volatile u16 *)0x0600E000)  // BG0 map (screen block 28)
#define MAP_ROOM ((volatile u16 *)0x0600E800)  // BG1 map (screen block 29)
#define OBJ_VRAM32 ((volatile u32 *)0x06010000)
#define OAM      ((volatile u16 *)0x07000000)  // 128 sprites, 4 halfwords each

enum {
    KEY_A = 1 << 0, KEY_B = 1 << 1, KEY_SELECT = 1 << 2, KEY_START = 1 << 3,
    KEY_RIGHT = 1 << 4, KEY_LEFT = 1 << 5, KEY_UP = 1 << 6, KEY_DOWN = 1 << 7,
    KEY_R = 1 << 8, KEY_L = 1 << 9,
};

// ---------------------------------------------------------------------------
// The room. The screen is 15 x 10 "cells" of 16 x 16 pixels. Row 0 and row 9 are
// the text bands; Kip can walk on cells x 1-13, y 1-8.
enum Meta { M_GRASS, M_TUFT, M_WATER, M_BRIDGE, M_SOIL, M_FLOWER, M_PEG, M_HEDGE };

#define DITCH_X   7   // the ditch runs down this column
#define BRIDGE_Y  5   // the bridge row
#define SEED_X    3
#define SEED_Y    2
#define PLOT_X    11
#define PLOT_Y    2
#define PEG_LEFT  6   // the two pegs either side of the bridge
#define PEG_RIGHT 8
#define START_X   2
#define START_Y   5

enum SeedState { SEED_ON_GROUND, SEED_CARRIED, SEED_PLANTED };

// ---------------------------------------------------------------------------
// Game state
static u16 held, pressed;        // buttons held now, buttons newly pressed this frame
static s32 cellX, cellY;         // Kip's cell (where he is, or where he's walking to)
static s32 pixX, pixY;           // Kip's top-left corner on screen, in pixels
static s32 stepLeft, stepDX, stepDY, stepSpeed;   // walking between cells
static s32 walkFrame;            // 0 or 1: which picture of Kip to show
static s32 bridge;               // 1 when the leaf bridge spans the ditch
static s32 seed;                 // enum SeedState
static s32 hints = 1;            // 1 when the hint line is shown
static s32 roomDirty, hintDirty; // 1 when that part of the screen needs redrawing
static u32 frames;               // counts every frame (drives ripples and the sparkle)
static s32 noteTimer, noteNext;
static s32 rippleTimer;           // counts down to the next ripple  // a second note waiting to play (for the bloom jingle)

// ---------------------------------------------------------------------------
// Small helpers

// Wait for the start of the next "vertical blank": the short gap after the last
// line is drawn. That's the safe time to change what's on screen.
static void wait_vblank(void)
{
    while (REG_VCOUNT >= 160) {}   // if we're already in the blank, let it finish
    while (REG_VCOUNT < 160) {}    // then wait for the next one to begin
}

static void copy32(volatile u32 *dst, const u32 *src, u32 words)
{
    while (words--) *dst++ = *src++;
}

// Put a 16 x 16 picture (made of four 8 x 8 tiles) at cell (cx, cy) of the room.
static void put_meta(s32 cx, s32 cy, s32 meta)
{
    u16 t = META_BASE + meta * 4;
    volatile u16 *m = MAP_ROOM + (cy * 2) * 32 + cx * 2;
    m[0] = t;  m[1] = t + 1;
    m[32] = t + 2;  m[33] = t + 3;
}

// Write text on the BG0 layer, row "ty" (0-19), from column "tx" (0-29).
// Spaces and unknown characters leave the tile empty.
static void put_text(s32 tx, s32 ty, const char *s, s32 width)
{
    volatile u16 *m = MAP_TEXT + ty * 32 + tx;
    for (s32 i = 0; i < width; i++) {
        u16 tile = 0;
        char c = *s;
        if (c) {
            s++;
            for (s32 k = 0; FONT_CHARS[k]; k++)
                if (FONT_CHARS[k] == c) { tile = 1 + k; break; }
        }
        m[i] = tile;
    }
}

// Play one beep on sound channel 1 (a square wave that fades out).
// "freq" is the channel's 11-bit rate value: bigger means higher.
static void beep(u16 freq)
{
    REG_SOUND1CNT_L = 0;                                 // no pitch sweep
    REG_SOUND1CNT_H = (15 << 12) | (3 << 8) | (2 << 6);  // full volume, fade, 50% wave
    REG_SOUND1CNT_X = freq | 0x8000;                     // set the pitch and start it
}

// ---------------------------------------------------------------------------
// The room

static s32 room_meta(s32 x, s32 y)
{
    if (x == 0 || x == 14) return M_HEDGE;
    if (x == DITCH_X) return (y == BRIDGE_Y && bridge) ? M_BRIDGE : M_WATER;
    if (y == BRIDGE_Y && (x == PEG_LEFT || x == PEG_RIGHT)) return M_PEG;
    if (x == PLOT_X && y == PLOT_Y) return seed == SEED_PLANTED ? M_FLOWER : M_SOIL;
    // Sprinkle tufts in a fixed pattern. "& 7" keeps the last 3 bits (0-7); it's used
    // instead of a remainder because the ARM7 has no divide instruction.
    return ((x * 5 + y * 3) & 7) < 2 ? M_TUFT : M_GRASS;
}

static void draw_room(void)
{
    for (s32 y = 1; y <= 8; y++)
        for (s32 x = 0; x <= 14; x++)
            put_meta(x, y, room_meta(x, y));
}

static void reset_room(void)
{
    cellX = START_X;  cellY = START_Y;
    pixX = cellX * 16;  pixY = cellY * 16;
    stepLeft = 0;
    bridge = 0;
    seed = SEED_ON_GROUND;
    roomDirty = hintDirty = 1;
}

// Can Kip stand on this cell?
static s32 walkable(s32 x, s32 y)
{
    if (x < 1 || x > 13 || y < 1 || y > 8) return 0;
    if (x == DITCH_X) return y == BRIDGE_Y && bridge;   // only across the bridge
    return 1;
}

// ---------------------------------------------------------------------------
// Kip's actions

static void use_seed(void)          // A button
{
    if (seed == SEED_ON_GROUND && cellX == SEED_X && cellY == SEED_Y) {
        seed = SEED_CARRIED;
        beep(0x762);
        hintDirty = 1;
    } else if (seed == SEED_CARRIED && cellX == PLOT_X && cellY == PLOT_Y) {
        seed = SEED_PLANTED;
        beep(0x7C0);
        noteNext = 0x7D6;  noteTimer = 10;   // second, higher note: the flower opens
        roomDirty = hintDirty = 1;
    }
}

static void pull_bridge(void)       // B button
{
    if (cellY == BRIDGE_Y && (cellX == PEG_LEFT || cellX == PEG_RIGHT)) {
        bridge ^= 1;
        beep(0x742);
        roomDirty = hintDirty = 1;
    }
}

static void update_kip(void)
{
    if (stepLeft) {                  // still walking to the next cell
        pixX += stepDX * stepSpeed;
        pixY += stepDY * stepSpeed;
        stepLeft -= stepSpeed;
        if ((stepLeft & 7) == 0) walkFrame ^= 1;   // swap pictures every 8 pixels
        return;
    }
    walkFrame = 0;
    if (pressed & KEY_A) use_seed();
    if (pressed & KEY_B) pull_bridge();

    s32 dx = 0, dy = 0;
    if (held & KEY_RIGHT) dx = 1;
    else if (held & KEY_LEFT) dx = -1;
    else if (held & KEY_UP) dy = -1;
    else if (held & KEY_DOWN) dy = 1;
    if (!(dx | dy) || !walkable(cellX + dx, cellY + dy)) return;

    cellX += dx;  cellY += dy;
    stepDX = dx;  stepDY = dy;
    stepSpeed = (held & KEY_R) ? 4 : 2;   // R: hurry (twice as fast)
    stepLeft = 16;
    update_kip();                         // take the first step this frame
}

// ---------------------------------------------------------------------------
// Sprites. Each is 3 halfwords: attr0 (y, shape, blending), attr1 (x, size), attr2 (tile).

static void set_sprite(s32 i, s32 x, s32 y, u16 a0, u16 a1, u16 tile)
{
    volatile u16 *o = OAM + i * 4;
    o[0] = (y & 0xFF) | a0;
    o[1] = (x & 0x1FF) | a1;
    o[2] = tile | (1 << 10);    // priority 1: in front of the room, behind the text
}

static void hide_sprite(s32 i)
{
    OAM[i * 4] = 1 << 9;        // "disable" flag
}

#define SQUARE16  0, (1 << 14)               // 16 x 16
#define SMALL8    0, 0                       // 8 x 8
#define SEE_THROUGH (1 << 10)                // blended with the room behind it

// The next thing to do, for L's sparkle. Returns 0 when there's nothing left.
static s32 next_goal(s32 *gx, s32 *gy)
{
    if (seed == SEED_ON_GROUND) { *gx = SEED_X; *gy = SEED_Y; return 1; }
    if (seed == SEED_PLANTED) return 0;
    if (!bridge) { *gx = cellX < DITCH_X ? PEG_LEFT : PEG_RIGHT; *gy = BRIDGE_Y; return 1; }
    *gx = PLOT_X; *gy = PLOT_Y; return 1;
}

static void draw_sprites(void)
{
    // Sprite 0: sparkle (front-most), 1: seed, 2: Kip, 3: Kip's shadow.
    s32 gx, gy;
    if ((held & KEY_L) && next_goal(&gx, &gy)) {
        s32 bob = (frames >> 3) & 3;
        set_sprite(0, gx * 16 + 4, gy * 16 - 6 - (bob == 3 ? 1 : bob), SMALL8, OBJ_SPARKLE);
    } else {
        hide_sprite(0);
    }

    if (seed == SEED_ON_GROUND)
        set_sprite(1, SEED_X * 16 + 4, SEED_Y * 16 + 6, SMALL8, OBJ_SEED);
    else if (seed == SEED_CARRIED)
        set_sprite(1, pixX + 9, pixY - 4, SMALL8, OBJ_SEED);   // held above Kip's head
    else
        hide_sprite(1);

    set_sprite(2, pixX, pixY - 3, SQUARE16, walkFrame ? OBJ_KIP_B : OBJ_KIP_A);
    set_sprite(3, pixX, pixY + 9, (1 << 14) | SEE_THROUGH, 0, OBJ_SHADOW);   // 16 x 8
}

// ---------------------------------------------------------------------------
// Text

static void draw_hint(void)
{
    const char *left = "", *right = "";
    if (hints) {
        right = "L LOOK R RUN";
        if (seed == SEED_PLANTED) { left = "IT BLOOMED. START TO RESET"; right = ""; }
        else if (seed == SEED_ON_GROUND) left = "A PICK UP SEED";
        else if (!bridge) left = "B PULL BRIDGE";
        else left = "A PLANT SEED";
    }
    // Left part: columns 1-16. Right part: columns 18-29. Column 17 stays a gap.
    // When the flower has bloomed the message is longer, so it uses the whole line.
    if (*right) { put_text(1, 18, left, 16); put_text(17, 18, "", 1); put_text(18, 18, right, 12); }
    else put_text(1, 18, left, 29);
}

// Ripple the ditch: rotate the three water colours one place.
static void ripple(void)
{
    u16 a = BG_PAL[4];
    BG_PAL[4] = BG_PAL[5];
    BG_PAL[5] = BG_PAL[6];
    BG_PAL[6] = a;
}

// ---------------------------------------------------------------------------

int main(void)
{
    REG_DISPCNT = 1 << 7;                    // screen off while we set up ("forced blank")

    copy32(VRAM32, BgTiles, sizeof BgTiles / 4);
    copy32(OBJ_VRAM32, ObjTiles, sizeof ObjTiles / 4);
    for (s32 i = 0; i < 16; i++) { BG_PAL[i] = BgPalette[i]; OBJ_PAL[i] = ObjPalette[i]; }
    for (s32 i = 0; i < 32 * 32; i++) { MAP_TEXT[i] = 0; MAP_ROOM[i] = 0; }
    for (s32 i = 0; i < 128; i++) hide_sprite(i);

    REG_BG0CNT = (28 << 8) | 0;              // text: map in block 28, drawn in front
    REG_BG1CNT = (29 << 8) | 1;              // room: map in block 29, behind the text
    REG_BG0VOFS = (u16)-4;                   // nudge the text 4 pixels down into the bands
    REG_BLDCNT = 1 << 9;                     // see-through sprites mix with the room (BG1)
    REG_BLDALPHA = 6 | (12 << 8);            // shadow: 6/16 of its colour, 12/16 of the ground

    REG_SOUNDCNT_X = 0x80;                   // sound on
    REG_SOUNDCNT_L = 0x1177;                 // channel 1 to both speakers, full volume
    REG_SOUNDCNT_H = 2;                      // the square-wave channels at full strength

    put_text(1, 0, "PLANTING PUZZLE", 15);
    put_text(22, 0, "ALPHA 1", 7);
    reset_room();
    draw_room();
    draw_hint();
    draw_sprites();

    // Mode 0 (tile layers), BG0 + BG1 + sprites on, sprite tiles stored in a simple row.
    REG_DISPCNT = 0 | (1 << 6) | (1 << 8) | (1 << 9) | (1 << 12);

    for (;;) {
        // 1. Read the buttons. The hardware gives 0 for "held", so flip the bits.
        u16 now = ~REG_KEYINPUT & 0x3FF;
        pressed = now & ~held;
        held = now;

        // 2. Game logic.
        if (pressed & KEY_START) reset_room();
        if (pressed & KEY_SELECT) { hints ^= 1; hintDirty = 1; }
        update_kip();
        if (noteTimer && --noteTimer == 0) beep(noteNext);
        frames++;

        // 3. Wait for the blank, then change the screen.
        wait_vblank();
        draw_sprites();
        if (roomDirty) { put_meta(DITCH_X, BRIDGE_Y, room_meta(DITCH_X, BRIDGE_Y));
                         put_meta(PLOT_X, PLOT_Y, room_meta(PLOT_X, PLOT_Y));
                         roomDirty = 0; }
        if (hintDirty) { draw_hint(); hintDirty = 0; }
        if (++rippleTimer == 12) { rippleTimer = 0; ripple(); }   // every 12 frames
    }
}
