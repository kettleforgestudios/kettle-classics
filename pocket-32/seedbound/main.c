// Seedbound for Pocket 32 (alpha 4): a side-scrolling platformer.
//
// Kip runs and jumps across a meadow to reach the flower at the far end. Seeds float
// along the way. Two cliffs are too high to jump: hold B and Kip heats up (he shakes, turns
// red and puffs steam) until he overheats and POPs high into the air as a fluffy piece of
// popcorn. He drifts down slowly and can be steered onto the cliff top, then turns back into
// a kernel when he lands. Glowing hot stones heat him up twice as fast.
//
// Controls (every button on the system does something):
//   D-pad left/right  run           A        jump (hold for higher)
//   Down + A          drop through a log
//   B                 hold to heat up and POP
//   R                 hold to sprint      L       hold to look further ahead
//   Start             start / pause      Select  hints on/off
//
// Built for Kernelcade's 2.5D view: four background layers at four depths, plus sprites.
//   BG3  sky and clouds        (back,  scrolls at 1/4 speed, clouds drift)
//   BG2  distant hills         (       scrolls at 1/2 speed)
//   BG1  the ground Kip runs on (      scrolls at full speed)
//   sprites: Kip, beetles, seeds, the flower (just in front of the ground)
//   BG0  dark foreground grass (front, scrolls at 1.5x speed)
//   sprites: the seed counter and messages (front-most)
// The water ripples by rotating palette colours, and Kip's shadow is see-through
// (the colour blending unit).
//
// Note for reading the code: the ARM7 chip has no divide instruction, so the code uses
// shifts (>> 3 means "divide by 8") and masks (& 63 means "remainder after dividing by 64").

typedef unsigned char u8;
typedef unsigned short u16;
typedef unsigned int u32;
typedef signed short s16;
typedef signed int s32;

#include "art.h"

// ---------------------------------------------------------------------------
// Hardware registers
#define REG16(a) (*(volatile u16 *)(a))
#define REG_DISPCNT   REG16(0x04000000)
#define REG_VCOUNT    REG16(0x04000006)
#define REG_BGCNT(n)  REG16(0x04000008 + 2 * (n))
#define REG_BGHOFS(n) REG16(0x04000010 + 4 * (n))
#define REG_BGVOFS(n) REG16(0x04000012 + 4 * (n))
#define REG_BLDCNT    REG16(0x04000050)
#define REG_BLDALPHA  REG16(0x04000052)
#define REG_SOUND1CNT_L REG16(0x04000060)
#define REG_SOUND1CNT_H REG16(0x04000062)
#define REG_SOUND1CNT_X REG16(0x04000064)
#define REG_SOUND2CNT_L REG16(0x04000068)
#define REG_SOUND2CNT_H REG16(0x0400006C)
#define REG_SOUND4CNT_L REG16(0x04000078)
#define REG_SOUND4CNT_H REG16(0x0400007C)
#define REG_SOUNDCNT_L  REG16(0x04000080)
#define REG_SOUNDCNT_H  REG16(0x04000082)
#define REG_SOUNDCNT_X  REG16(0x04000084)
#define REG_KEYINPUT  REG16(0x04000130)

#define BG_PAL    ((volatile u16 *)0x05000000)
#define OBJ_PAL   ((volatile u16 *)0x05000200)
#define BG_VRAM   ((volatile u32 *)0x06000000)
#define OBJ_VRAM  ((volatile u32 *)0x06010000)
#define OAM       ((volatile u16 *)0x07000000)
// "Screen blocks" hold the maps (which tile goes where). Each is 32 x 32 entries, 2 KB.
#define SCREEN_BLOCK(n) ((volatile u16 *)(0x06000000 + (n) * 0x800))
#define SB_FRONT 24   // BG0: 64 x 32 (blocks 24 and 25)
#define SB_GROUND 26  // BG1: 64 x 32 (blocks 26 and 27)
#define SB_HILLS 28   // BG2: 32 x 32
#define SB_SKY 29     // BG3: 32 x 32

enum {
    KEY_A = 1 << 0, KEY_B = 1 << 1, KEY_SELECT = 1 << 2, KEY_START = 1 << 3,
    KEY_RIGHT = 1 << 4, KEY_LEFT = 1 << 5, KEY_UP = 1 << 6, KEY_DOWN = 1 << 7,
    KEY_R = 1 << 8, KEY_L = 1 << 9,
};

// Tile codes in the level (the same numbers as level.py)
enum Tile { T_AIR, T_DIRT, T_LOG, T_STONE, T_WATER, T_GOAL };

// ---------------------------------------------------------------------------
// Tuning. Positions and speeds are in 1/16ths of a pixel, so slow speeds are smooth.
#define SUB 4                 // 1 pixel = 16 sub-pixels = 1 << 4
#define KIP_W 10              // Kip's body, in pixels (smaller than his 16 x 16 picture)
#define KIP_H 14
#define WALK_SPEED 24         // 1.5 pixels a frame
#define SPRINT_SPEED 40       // 2.5 pixels a frame
#define GRAVITY 4
#define MAX_FALL 72
#define JUMP_SPEED 70
#define JUMP_CUT 26           // letting go of A early caps the rise at this speed
#define COYOTE_FRAMES 6       // you can still jump a moment after running off an edge
#define JUMP_BUFFER 6         // pressing A just before landing still jumps

// The pop. Heat counts up while B is held: 1 a frame on plain ground, 2 on a hot stone.
#define HEAT_MAX 64           // full heat = POP (about one second on plain ground)
#define HEAT_COOL 3           // let go of B early and he cools off this fast
#define POP_SPEED 116         // launch speed: about 105 pixels (13 tiles) straight up
#define POP_GRAVITY 2         // as popcorn he falls with half the pull...
#define POP_FALL 32           // ...and never faster than 2 pixels a frame (a slow drift)
#define POP_DRIFT 16          // and can be steered at 1 pixel a frame

enum State { S_TITLE, S_PLAY, S_PAUSED, S_SPLASH, S_GOAL };

// ---------------------------------------------------------------------------
// Game state
static u8 level[LEVEL_H][LEVEL_W];     // a working copy of the level
static u16 held, pressed;
static s32 state;
static u32 frames;

static s32 kx, ky, kvx, kvy;           // Kip's body: top-left corner and speed (sub-pixels)
static s32 onGround, coyote, jumpBuf, dropTimer, facingLeft, runAnim, hurtTimer;
static s32 seedsHeld, checkX, checkY, stateTimer, hints = 1;

static u8 seedTaken[SEED_COUNT];
static s32 beetleX[BEETLE_COUNT], beetleDir[BEETLE_COUNT], beetleSquash[BEETLE_COUNT];
static u8 beetleAlive[BEETLE_COUNT];
static s32 heat;                       // 0 .. HEAT_MAX: how hot Kip is
static s32 heatHeld;                   // B was pressed on the ground and is still held
static s32 popped;                     // 1 while Kip is popcorn (from the pop until he lands)

static s32 camX;                       // camera, in sub-pixels
static s32 colOwner[64];               // which level column each map column shows now

#define MAX_FX 16                      // sparkles (splashes, stomps, pick-ups) and steam puffs
static s32 fxX[MAX_FX], fxY[MAX_FX], fxVX[MAX_FX], fxVY[MAX_FX], fxLife[MAX_FX];
static u8 fxPuff[MAX_FX];              // 1 = a puff of steam (floats up), 0 = a sparkle (falls)

static u16 oamBuf[128 * 4];            // sprites are built here, then copied in the blank
static s32 oamNext;

// A little queue of notes, so pick-ups and the goal can play short tunes.
static u16 noteFreq[8];
static u8 noteWait[8], noteCount, noteTimer;

// ---------------------------------------------------------------------------
// Helpers

static void wait_vblank(void)
{
    while (REG_VCOUNT >= 160) {}
    while (REG_VCOUNT < 160) {}
}

static void copy32(volatile u32 *dst, const u32 *src, u32 words)
{
    while (words--) *dst++ = *src++;
}

static s32 abs32(s32 v) { return v < 0 ? -v : v; }

// Square-wave beep on channel 1. Bigger "freq" is higher (it's the hardware's rate value).
static void beep(u16 freq, u16 length)
{
    REG_SOUND1CNT_L = 0;
    REG_SOUND1CNT_H = (13 << 12) | (length << 8) | (2 << 6);
    REG_SOUND1CNT_X = freq | 0x8000;
}

// A falling "pew" for jumps on channel 2.
static void blip(u16 freq)
{
    REG_SOUND2CNT_L = (10 << 12) | (1 << 8) | (1 << 6);
    REG_SOUND2CNT_H = freq | 0x8000;
}

// A burst of noise on channel 4 (splash, stomp).
static void noise(u16 length, u16 pitch)
{
    REG_SOUND4CNT_L = (12 << 12) | (length << 8);
    REG_SOUND4CNT_H = pitch | 0x8000;
}

static void tune(const u16 *freqs, s32 n, s32 gap)
{
    for (s32 i = 0; i < n && i < 8; i++) { noteFreq[i] = freqs[i]; noteWait[i] = (u8)gap; }
    noteCount = (u8)n;
    noteTimer = 1;
}

static void update_tune(void)
{
    if (!noteCount || --noteTimer) return;
    beep(noteFreq[0], 2);
    noteTimer = noteWait[0];
    for (s32 i = 1; i < noteCount; i++) { noteFreq[i - 1] = noteFreq[i]; noteWait[i - 1] = noteWait[i]; }
    noteCount--;
}

// The ARM7 has no divide instruction. The compiler sometimes turns a counting loop into
// a division anyway, and then calls these helpers, so here they are: long division in binary.
unsigned int __aeabi_uidiv(unsigned int n, unsigned int d);
unsigned long long __aeabi_uidivmod(unsigned int n, unsigned int d);
unsigned long long __aeabi_uidivmod(unsigned int n, unsigned int d)
{
    unsigned int q = 0, r = 0;
    for (s32 bit = 31; bit >= 0; bit--) {
        r = (r << 1) | ((n >> bit) & 1);
        if (r >= d) { r -= d; q |= 1u << bit; }
    }
    return q | ((unsigned long long)r << 32);   // quotient in r0, remainder in r1
}
unsigned int __aeabi_uidiv(unsigned int n, unsigned int d) { return (unsigned int)__aeabi_uidivmod(n, d); }

// ---------------------------------------------------------------------------
// The level

static s32 cell(s32 tx, s32 ty)
{
    if (tx < 0 || tx >= LEVEL_W) return T_DIRT;   // invisible walls at both ends
    if (ty < 0 || ty >= LEVEL_H) return T_AIR;
    return level[ty][tx];
}
static s32 solid(s32 c) { return c == T_DIRT || c == T_STONE; }
static s32 one_way(s32 c) { return c == T_LOG; }

// Which picture to show for a level cell. Ground looks at its neighbours so grass only
// grows on top and cliffs get a dark outline.
static u16 cell_picture(s32 x, s32 y)
{
    s32 c = cell(x, y);
    u32 h = (u32)(x * 73) ^ (u32)(y * 151);   // a fixed "random" number for this cell
    switch (c) {
    case T_DIRT: {
        s32 edges = (!solid(cell(x - 1, y)) ? 1 : 0) | (!solid(cell(x + 1, y)) ? 2 : 0);
        if (x == 0) edges &= 2;
        if (x == LEVEL_W - 1) edges &= 1;
        if (!solid(cell(x, y - 1))) return (x & 1 ? G_GRASS1_0 : G_GRASS0_0) + edges;
        h &= 7;
        return (h == 0 ? G_DIRT2_0 : h < 4 ? G_DIRT1_0 : G_DIRT0_0) + edges;
    }
    case T_LOG:
        if (cell(x - 1, y) != T_LOG) return G_LOG_L;
        if (cell(x + 1, y) != T_LOG) return G_LOG_R;
        return G_LOG_M;
    case T_STONE: return G_HOT_STONE;
    case T_WATER: return cell(x, y - 1) == T_WATER ? G_WATER : G_WATER_TOP;
    case T_AIR:
        // Now and then a flower, pebble or tuft sits on top of the grass.
        if (cell(x, y + 1) == T_DIRT && (h & 7) == 3) return G_DECO0 + ((h >> 3) & 1) + ((h >> 5) & 1);
        return 0;
    }
    return 0;
}

// Write one cell's picture into the ground map. The map is 64 columns wide and the level
// is 256, so column x lands in map column x & 63 (it wraps round as the camera moves).
static void draw_cell(s32 x, s32 y)
{
    s32 mx = x & 63;
    volatile u16 *sb = SCREEN_BLOCK(SB_GROUND + (mx >> 5));
    sb[y * 32 + (mx & 31)] = cell_picture(x, y) | (1 << 12);   // palette 1
}

static void draw_column(s32 x)
{
    for (s32 y = 0; y < LEVEL_H; y++) draw_cell(x, y);
    colOwner[x & 63] = x;
}

// ---------------------------------------------------------------------------
// Effects

static void spawn_fx(s32 x, s32 y, s32 count, s32 spread)
{
    for (s32 i = 0; i < MAX_FX && count; i++) {
        if (fxLife[i]) continue;
        s32 k = (s32)((frames * 7 + (u32)i * 13) & 15) - 8;
        fxX[i] = x << SUB; fxY[i] = y << SUB;
        fxVX[i] = k * spread;
        fxVY[i] = -40 - ((count * 9) & 15);
        fxLife[i] = 22;
        fxPuff[i] = 0;
        count--;
    }
}

// One puff of steam that floats up and fades.
static void spawn_puff(s32 x, s32 y, s32 vx, s32 vy, s32 life)
{
    for (s32 i = 0; i < MAX_FX; i++) {
        if (fxLife[i]) continue;
        fxX[i] = x << SUB; fxY[i] = y << SUB; fxVX[i] = vx; fxVY[i] = vy;
        fxLife[i] = life; fxPuff[i] = 1;
        return;
    }
}

static void update_fx(void)
{
    for (s32 i = 0; i < MAX_FX; i++) {
        if (!fxLife[i]) continue;
        fxLife[i]--;
        fxX[i] += fxVX[i]; fxY[i] += fxVY[i];
        if (fxPuff[i]) { fxVX[i] -= fxVX[i] >> 3; fxVY[i] -= fxVY[i] >> 4; }   // puffs slow down
        else fxVY[i] += 3;                                                    // sparkles fall
    }
}

// ---------------------------------------------------------------------------
// Starting over

static void reset_game(void)
{
    const u8 *src = LevelStart;
    u8 *dst = &level[0][0];
    for (s32 i = 0; i < LEVEL_W * LEVEL_H; i++) dst[i] = src[i];
    for (s32 i = 0; i < SEED_COUNT; i++) seedTaken[i] = 0;
    for (s32 i = 0; i < BEETLE_COUNT; i++) {
        beetleX[i] = BeetleXY[i * 2] << SUB; beetleDir[i] = -1; beetleAlive[i] = 1; beetleSquash[i] = 0;
    }
    for (s32 i = 0; i < MAX_FX; i++) fxLife[i] = 0;
    checkX = START_X << SUB; checkY = START_Y << SUB;
    kx = checkX + (3 << SUB); ky = checkY;   // (the start point is the picture; the body is 3 px in)
    kvx = kvy = 0; onGround = 0; facingLeft = 0; hurtTimer = 0; seedsHeld = 0;
    heat = heatHeld = popped = 0;
    camX = 0;
    for (s32 i = 0; i < 64; i++) colOwner[i] = -1;
}

// ---------------------------------------------------------------------------
// Kip

static void move_x(void)
{
    s32 nx = kx + kvx;
    if (nx < 0) { nx = 0; kvx = 0; }
    s32 top = (ky >> SUB) >> 3, bot = ((ky >> SUB) + KIP_H - 1) >> 3;
    if (kvx > 0) {
        s32 tx = ((nx >> SUB) + KIP_W - 1) >> 3;
        for (s32 ty = top; ty <= bot; ty++)
            if (solid(cell(tx, ty))) { nx = ((tx << 3) - KIP_W) << SUB; kvx = 0; break; }
    } else if (kvx < 0) {
        s32 tx = (nx >> SUB) >> 3;
        for (s32 ty = top; ty <= bot; ty++)
            if (solid(cell(tx, ty))) { nx = ((tx + 1) << 3) << SUB; kvx = 0; break; }
    }
    kx = nx;
}

static void move_y(void)
{
    s32 ny = ky + kvy;
    s32 left = (kx >> SUB) >> 3, right = ((kx >> SUB) + KIP_W - 1) >> 3;
    onGround = 0;
    if (kvy >= 0) {
        s32 oldBottom = (ky >> SUB) + KIP_H;                  // first pixel row below Kip
        s32 feet = ((ny + 15) >> SUB) + KIP_H - 1;            // lowest pixel row of Kip (rounded up)
        s32 ty = feet >> 3;
        for (s32 tx = left; tx <= right; tx++) {
            s32 c = cell(tx, ty);
            if (solid(c) || (one_way(c) && !dropTimer && oldBottom <= (ty << 3))) {
                ny = ((ty << 3) - KIP_H) << SUB;
                kvy = 0;
                onGround = 1;
                break;
            }
        }
    } else {
        s32 ty = (ny >> SUB) >> 3;
        for (s32 tx = left; tx <= right; tx++)
            if (solid(cell(tx, ty))) { ny = ((ty + 1) << 3) << SUB; kvy = 0; break; }
    }
    ky = ny;
}

static s32 kip_center_x(void) { return (kx >> SUB) + (KIP_W >> 1); }
static s32 kip_center_y(void) { return (ky >> SUB) + (KIP_H >> 1); }

// The hot stone Kip is standing on or right next to, or -1.
static s32 stone_here(void)
{
    s32 tx = kip_center_x() >> 3, feetRow = ((ky >> SUB) + KIP_H) >> 3;
    for (s32 i = 0; i < STONE_COUNT; i++) {
        s32 sx = StoneInfo[i * 2], sy = StoneInfo[i * 2 + 1];
        if (feetRow == sy && tx >= sx - 1 && tx <= sx + 2) return i;   // also right up against the cliff
    }
    return -1;
}

// POP! Kip overheats and bursts into popcorn, shooting straight up.
static void pop(void)
{
    popped = 1;
    heat = 0; heatHeld = 0;
    kvy = -POP_SPEED;
    kvx = 0;
    coyote = 0; jumpBuf = 0;
    noise(2, 0x21);                       // the bang
    blip(0x7B0);                          // and a high "pew"
    s32 cx = kip_center_x(), cy = (ky >> SUB) + KIP_H;
    for (s32 k = -2; k <= 2; k++) spawn_puff(cx + k * 3, cy - 4, k * 14, -8 - abs32(k) * 4, 24);
    spawn_fx(cx, cy - 6, 4, 4);
}

// Heating up: while B is held on the ground, Kip stands still and the heat climbs.
// Let go early and he cools back down. Returns 1 while he is heating (so he can't run).
static s32 update_heat(void)
{
    if ((pressed & KEY_B) && onGround && !popped) heatHeld = 1;   // a fresh press starts it
    if (!(held & KEY_B)) heatHeld = 0;
    if (!heatHeld || !onGround || popped) {
        heat -= HEAT_COOL;
        if (heat < 0) heat = 0;
        return 0;
    }
    heat += stone_here() >= 0 ? 2 : 1;    // hot stones heat him twice as fast
    // A sizzle that climbs in pitch, and steam once he's halfway there.
    if ((frames & 7) == 0) blip((u16)(0x400 + heat * 10));
    if (heat > HEAT_MAX / 2 && (frames & 7) == 4)
        spawn_puff(kip_center_x() + (s32)(frames & 6) - 3, ky >> SUB, ((s32)(frames & 8) - 4) * 2, -18, 20);
    if (heat >= HEAT_MAX) { pop(); return 0; }
    return 1;
}

static void hurt(s32 fromLeft)
{
    if (hurtTimer) return;
    hurtTimer = 70;
    heatHeld = 0;                         // a bump cools Kip right off
    kvx = fromLeft ? 36 : -36;
    kvy = -44;
    if (seedsHeld) { seedsHeld--; spawn_fx(kip_center_x(), kip_center_y(), 3, 4); }
    noise(2, 0x52);
    beep(0x400, 2);
}

static void update_kip(void)
{
    s32 dir = (held & KEY_RIGHT) ? 1 : (held & KEY_LEFT) ? -1 : 0;
    if (dir) facingLeft = dir < 0;
    if (update_heat()) dir = 0;           // heating up: Kip plants his feet and shakes

    // Running: speed up toward the target speed, slow down when no direction is held.
    // As popcorn he only drifts gently.
    s32 target = dir * (popped ? POP_DRIFT : (held & KEY_R) ? SPRINT_SPEED : WALK_SPEED);
    s32 accel = onGround ? 2 : 1;
    if (kvx < target) { kvx += accel; if (kvx > target) kvx = target; }
    else if (kvx > target) { kvx -= accel; if (kvx < target) kvx = target; }

    // Jumping, with a little forgiveness on both sides of the edge.
    if (onGround) coyote = COYOTE_FRAMES; else if (coyote) coyote--;
    if (pressed & KEY_A) jumpBuf = JUMP_BUFFER; else if (jumpBuf) jumpBuf--;
    if (dropTimer) dropTimer--;
    if (jumpBuf && coyote) {
        s32 under = cell(kip_center_x() >> 3, ((ky >> SUB) + KIP_H) >> 3);
        if ((held & KEY_DOWN) && one_way(under)) {
            dropTimer = 10;                   // Down + A: drop through
        } else {
            kvy = -JUMP_SPEED;
            heatHeld = 0;                     // jumping stops the heating
            blip(0x6A0);
        }
        jumpBuf = 0; coyote = 0;
    }
    if (!popped && !(held & KEY_A) && kvy < -JUMP_CUT) kvy = -JUMP_CUT;
    if (popped && kvy > 0) {              // popcorn floats down
        kvy += POP_GRAVITY;
        if (kvy > POP_FALL) kvy = POP_FALL;
    } else {
        kvy += GRAVITY;
        if (kvy > MAX_FALL) kvy = MAX_FALL;
    }

    move_x();
    move_y();
    if (popped && onGround) {             // landed: back to being a kernel
        popped = 0;
        noise(1, 0x44);
        spawn_puff(kip_center_x() - 5, (ky >> SUB) + KIP_H - 3, -10, -4, 14);
        spawn_puff(kip_center_x() + 5, (ky >> SUB) + KIP_H - 3, 10, -4, 14);
    }
    if (onGround && abs32(kvx) > 2) runAnim += abs32(kvx); else if (onGround) runAnim = 0;
    if (hurtTimer) hurtTimer--;

    // Restart points: walking over a hot stone saves your place.
    // (Near it counts too: a pop can carry Kip over the stone itself.)
    s32 st = onGround ? stone_here() : -1;
    if (st >= 0) {
        s32 sx = StoneInfo[st * 2], sy = StoneInfo[st * 2 + 1];
        checkX = ((sx - 1) * 8) << SUB; checkY = ((sy * 8) - KIP_H) << SUB;
    }

    // Water (or falling off the bottom): splash, then try again from the restart point.
    s32 cx = kip_center_x() >> 3, cy = ((ky >> SUB) + KIP_H - 3) >> 3;
    if (cell(cx, cy) == T_WATER || (ky >> SUB) > 160) {
        spawn_fx(kip_center_x(), 146, 8, 5);
        noise(3, 0x63);
        state = S_SPLASH; stateTimer = 50;
        return;
    }

    // Seeds
    for (s32 i = 0; i < SEED_COUNT; i++) {
        if (seedTaken[i]) continue;
        s32 dx = SeedXY[i * 2] + 4 - kip_center_x(), dy = SeedXY[i * 2 + 1] + 4 - kip_center_y();
        if (abs32(dx) < 10 && abs32(dy) < 11) {
            seedTaken[i] = 1;
            if (seedsHeld < 99) seedsHeld++;
            static const u16 ding[] = {0x780, 0x7A0};
            tune(ding, 2, 4);
            spawn_fx(SeedXY[i * 2] + 4, SeedXY[i * 2 + 1] + 4, 2, 2);
        }
    }

    // Beetles: land on top to squash them, bump into one and you get knocked back.
    for (s32 i = 0; i < BEETLE_COUNT; i++) {
        if (!beetleAlive[i]) continue;
        s32 bx = (beetleX[i] >> SUB) + 8, by = BeetleXY[i * 2 + 1] + 10;
        s32 dx = kip_center_x() - bx, dy = kip_center_y() - by;
        if (abs32(dx) > 11 || abs32(dy) > 11) continue;
        if (kvy > 0 && dy < -2) {
            beetleAlive[i] = 0; beetleSquash[i] = 40;
            kvy = (held & KEY_A) ? -64 : -44;      // hold A to bounce higher
            noise(1, 0x31);
            beep(0x700, 1);
            spawn_fx(bx, by - 4, 3, 3);
        } else {
            hurt(dx < 0);
        }
    }

    // The flower!
    s32 gx = GOAL_X + 8 - kip_center_x(), gy = GOAL_Y + 20 - kip_center_y();
    if (abs32(gx) < 12 && abs32(gy) < 20) {
        state = S_GOAL; stateTimer = 0;
        static const u16 fanfare[] = {0x6B0, 0x721, 0x75B, 0x783, 0x75B, 0x783, 0x7AC};
        tune(fanfare, 7, 7);
        spawn_fx(GOAL_X + 8, GOAL_Y + 6, 10, 4);
    }
}

static void update_beetles(void)
{
    for (s32 i = 0; i < BEETLE_COUNT; i++) {
        if (beetleSquash[i]) { beetleSquash[i]--; continue; }
        if (!beetleAlive[i]) continue;
        s32 x = beetleX[i] + beetleDir[i] * 8;          // half a pixel a frame
        s32 front = (x >> SUB) + (beetleDir[i] > 0 ? 15 : 0);
        s32 feetRow = (BeetleXY[i * 2 + 1] + 14) >> 3;
        // Turn round at walls and at edges.
        if (solid(cell(front >> 3, feetRow - 1)) || !solid(cell(front >> 3, feetRow)))
            beetleDir[i] = -beetleDir[i];
        else
            beetleX[i] = x;
    }
}

// ---------------------------------------------------------------------------
// Sprites. attr0: y, shape, see-through; attr1: x, size, flip; attr2: tile, priority, palette.
#define SHAPE_SQUARE 0
#define SHAPE_WIDE (1 << 14)
#define SHAPE_TALL (2 << 14)
#define SIZE_0 0
#define SIZE_1 (1 << 14)
#define SIZE_2 (2 << 14)
#define FLIP_H (1 << 12)
#define SEE_THROUGH (1 << 10)
#define PRIO(p) ((p) << 10)
#define PAL(p) ((p) << 12)

static void sprite(s32 x, s32 y, u16 a0, u16 a1, u16 a2)
{
    if (oamNext >= 128 || x < -32 || x > 240 || y < -32 || y > 160) return;
    u16 *o = &oamBuf[oamNext++ * 4];
    o[0] = (u16)((y & 0xFF) | a0);
    o[1] = (u16)((x & 0x1FF) | a1);
    o[2] = a2;
}

static s32 font_index(char c)
{
    for (s32 k = 0; FONT_CHARS[k]; k++) if (FONT_CHARS[k] == c) return k;
    return -1;
}

// Text made of sprites, so it stays put while the layers scroll. Big letters are 8 x 16.
static void text(s32 x, s32 y, const char *s, s32 big)
{
    for (; *s; s++, x += big ? 8 : 5) {
        s32 k = font_index(*s);
        if (k < 0) continue;
        if (big) sprite(x, y, SHAPE_TALL, SIZE_0, (u16)(O_FONT_BIG + k * 2) | PRIO(0));
        else sprite(x, y, SHAPE_SQUARE, SIZE_0, (u16)(O_FONT_SMALL + k) | PRIO(0));
    }
}

static s32 text_width(const char *s, s32 big)
{
    s32 n = 0;
    while (*s++) n++;
    return n * (big ? 8 : 5);
}

static void center_text(s32 y, const char *s, s32 big) { text(120 - (text_width(s, big) >> 1), y, s, big); }

static void build_sprites(void)
{
    oamNext = 0;
    s32 cam = camX >> SUB;

    // Front-most first: the seed counter and messages.
    sprite(4, 3, SHAPE_SQUARE, SIZE_0, O_SEED | PRIO(0));
    char num[4] = {'X', (char)('0' + (seedsHeld >= 10 ? 1 : 0)), 0, 0};
    s32 n = seedsHeld; while (n >= 10) n -= 10;
    if (seedsHeld >= 10) { s32 t = 0, m = seedsHeld; while (m >= 10) { m -= 10; t++; } num[1] = (char)('0' + t); num[2] = (char)('0' + n); }
    else num[1] = (char)('0' + n);
    text(13, 4, num, 0);

    if (state == S_TITLE) {
        center_text(36, "SEEDBOUND", 1);
        if (frames & 32) center_text(64, "PRESS START", 0);
    } else if (state == S_PAUSED) {
        center_text(60, "PAUSED", 1);
    } else if (state == S_GOAL && stateTimer > 40) {
        center_text(40, "IT BLOOMED!", 1);
        if (stateTimer > 100 && (frames & 32)) center_text(66, "START TO PLAY AGAIN", 0);
    }

    // Hints over Kip's head.
    if (hints && state == S_PLAY && onGround && !heat && stone_here() >= 0) {
        const char *h = "HOLD B TO POP";
        text((kx >> SUB) + 5 - cam - (text_width(h, 0) >> 1), (ky >> SUB) - 14, h, 0);
    }

    // The heat meter over Kip's head, in eighths.
    s32 sx = (kx >> SUB) - 3 - cam, sy = (ky >> SUB) - 2 + 1;
    if (heat && state == S_PLAY) {
        s32 bar = heat >> 3; if (bar > 8) bar = 8;
        sprite(sx, sy - 9, SHAPE_WIDE, SIZE_0, (u16)(O_HEAT0 + bar * 2) | PRIO(1));
    }

    // Sparkles
    for (s32 i = 0; i < MAX_FX; i++)
        if (fxLife[i] && (fxLife[i] > 6 || (frames & 1)))
            sprite((fxX[i] >> SUB) - 4 - cam, (fxY[i] >> SUB) - 4, SHAPE_SQUARE, SIZE_0,
                   (fxPuff[i] ? O_PUFF : O_SPARKLE) | PRIO(1));

    // Kip (blinks while hurt; hidden after a splash). While heating he shakes harder and
    // harder and uses palette 3, which turns red. As popcorn he wobbles from side to side.
    if (state != S_SPLASH && !(hurtTimer & 4)) {
        if (popped) {
            sprite(sx, sy, SHAPE_SQUARE, SIZE_1 | ((frames & 16) ? FLIP_H : 0), O_POPCORN | PRIO(1));
            if (sy < -12) sprite(sx + 4, 0, SHAPE_SQUARE, SIZE_0, O_PUFF | PRIO(0));   // off the top: show where he is
        } else {
            s32 f = !onGround ? 3 : runAnim ? 1 + ((runAnim >> 7) & 1) : 0;
            if (state == S_GOAL) f = (stateTimer & 16) ? 3 : 0;
            s32 shake = heat > HEAT_MAX * 3 / 4 ? ((frames & 2) ? 1 : -1) : heat > HEAT_MAX / 3 ? ((frames & 4) ? 1 : 0) : 0;
            sprite(sx + shake, sy, SHAPE_SQUARE, SIZE_1 | (facingLeft ? FLIP_H : 0),
                   (u16)(O_KIP0 + f * 4) | PRIO(1) | (heat ? PAL(3) : 0));
        }
    }

    // Seeds bob up and down.
    for (s32 i = 0; i < SEED_COUNT; i++) {
        if (seedTaken[i]) continue;
        s32 bob = ((frames + (u32)i * 5) >> 3) & 3; if (bob == 3) bob = 1;
        sprite(SeedXY[i * 2] - cam, SeedXY[i * 2 + 1] - bob, SHAPE_SQUARE, SIZE_0, O_SEED | PRIO(1));
    }

    // Beetles
    for (s32 i = 0; i < BEETLE_COUNT; i++) {
        s32 bx = (beetleX[i] >> SUB) - cam, by = BeetleXY[i * 2 + 1] - 2;
        if (beetleAlive[i])
            sprite(bx, by, SHAPE_SQUARE, SIZE_1 | (beetleDir[i] < 0 ? FLIP_H : 0),
                   (u16)(((frames >> 3) & 1) ? O_BEETLE1 : O_BEETLE0) | PRIO(1) | PAL(1));
        else if (beetleSquash[i] && (beetleSquash[i] > 10 || (frames & 2)))
            sprite(bx, by, SHAPE_SQUARE, SIZE_1, O_SQUASHED | PRIO(1) | PAL(1));
    }

    // The flower sways a pixel and opens when Kip reaches it.
    s32 sway = ((frames >> 5) & 1);
    sprite(GOAL_X - cam + sway, GOAL_Y, SHAPE_TALL, SIZE_2, (state == S_GOAL ? O_BLOOM : O_BUD) | PRIO(1) | PAL(2));

    // Kip's see-through shadow on the ground below him.
    if (state != S_SPLASH) {
        s32 tx = kip_center_x() >> 3;
        for (s32 ty = ((ky >> SUB) + KIP_H) >> 3; ty < LEVEL_H; ty++) {
            s32 c = cell(tx, ty);
            if (solid(c) || one_way(c)) {
                s32 gy = (ty << 3) + (c == T_DIRT || c == T_STONE ? 2 : 0) - 4;   // centre it on the surface
                if (gy - ((ky >> SUB) + KIP_H) < 48)
                    sprite(sx, gy, SHAPE_WIDE | SEE_THROUGH, SIZE_1, O_SHADOW | PRIO(1));
                break;
            }
            if (c == T_WATER) break;
        }
    }

    for (s32 i = oamNext; i < 128; i++) oamBuf[i * 4] = 1 << 9;   // hide the rest
}

// ---------------------------------------------------------------------------
// Camera and scrolling

static void update_camera(void)
{
    s32 look = (held & KEY_L) ? 70 : 24;                  // L: look further ahead
    s32 target = ((kx >> SUB) - 112 + (facingLeft ? -look : look)) << SUB;
    if (state == S_TITLE) target = 0;
    camX += (target - camX) >> 3;
    if (camX < 0) camX = 0;
    if (camX > ((LEVEL_W * 8 - 240) << SUB)) camX = (LEVEL_W * 8 - 240) << SUB;
}

static void stream_columns(void)
{
    s32 c0 = (camX >> SUB) >> 3;
    for (s32 c = c0 - 1; c <= c0 + 31; c++) {
        if (c < 0 || c >= LEVEL_W) continue;
        if (colOwner[c & 63] != c) draw_column(c);
    }
}

static void set_scroll(void)
{
    s32 cam = camX >> SUB;
    REG_BGHOFS(1) = (u16)cam;                               // ground: full speed
    REG_BGHOFS(2) = (u16)(cam >> 1);                        // hills: half
    REG_BGHOFS(3) = (u16)((cam >> 2) + (frames >> 3));      // sky: a quarter, plus drifting clouds
    REG_BGHOFS(0) = (u16)(cam + (cam >> 1));                // foreground: one and a half
}

// Kip's heating colours: blend his body colours (1-3 in palette 0) toward red as the heat
// rises, into palette 3. Close to popping he flickers white-hot.
static u16 mix(u16 a, u16 b, s32 t)      // t = 0 (all a) .. 16 (all b)
{
    s32 r = (a & 31) + ((((b & 31) - (a & 31)) * t) >> 4);
    s32 g = ((a >> 5) & 31) + (((((b >> 5) & 31) - ((a >> 5) & 31)) * t) >> 4);
    s32 bl = ((a >> 10) & 31) + (((((b >> 10) & 31) - ((a >> 10) & 31)) * t) >> 4);
    return (u16)(r | (g << 5) | (bl << 10));
}

static void heat_palette(void)
{
    s32 t = (heat << 4) / HEAT_MAX;      // HEAT_MAX is a power of two, so this is a shift
    u16 to = (t > 12 && (frames & 2)) ? 0x7FFF : 0x0C5F;   // white-hot flicker, or red
    for (s32 c = 1; c <= 3; c++) OBJ_PAL[16 * 3 + c] = mix(ObjPalette[c], to, t);
}

static void ripple(void)
{
    volatile u16 *p = BG_PAL + 16 * 1;   // the ground palette
    u16 a = p[12];
    p[12] = p[13]; p[13] = p[14]; p[14] = a;
}

// ---------------------------------------------------------------------------

static void load_map(s32 sb, const u16 *src, s32 width)
{
    for (s32 y = 0; y < 20; y++)
        for (s32 x = 0; x < width; x++)
            SCREEN_BLOCK(sb + (x >> 5))[y * 32 + (x & 31)] = src[y * width + x];
}

int main(void)
{
    REG_DISPCNT = 1 << 7;                                   // screen off while we set up

    copy32(BG_VRAM, BgTiles, sizeof BgTiles / 4);
    copy32(OBJ_VRAM, ObjTiles, sizeof ObjTiles / 4);
    for (s32 i = 0; i < 64; i++) BG_PAL[i] = BgPalette[i];
    for (s32 i = 0; i < 64; i++) OBJ_PAL[i] = ObjPalette[i];
    for (s32 i = 0; i < 6 * 1024; i++) SCREEN_BLOCK(SB_FRONT)[i] = 0;   // blocks 24-29
    load_map(SB_SKY, SkyMap, SKYMAP_W);
    load_map(SB_HILLS, HillsMap, HILLSMAP_W);
    load_map(SB_FRONT, FrontMap, FRONTMAP_W);

    // Layer setup: priority (0 = front), tiles from block 0, map block, map size.
    REG_BGCNT(0) = 0 | (SB_FRONT << 8) | (1 << 14);         // 64 x 32
    REG_BGCNT(1) = 1 | (SB_GROUND << 8) | (1 << 14);        // 64 x 32
    REG_BGCNT(2) = 2 | (SB_HILLS << 8);
    REG_BGCNT(3) = 3 | (SB_SKY << 8);
    REG_BLDCNT = (1 << 9) | (1 << 10) | (1 << 11);          // see-through sprites mix with what's behind
    REG_BLDALPHA = 7 | (10 << 8);

    REG_SOUNDCNT_X = 0x80;                                  // sound on
    REG_SOUNDCNT_L = 0xBB77;                                // channels 1, 2 and 4, both speakers
    REG_SOUNDCNT_H = 2;

    reset_game();
    state = S_TITLE;
    stream_columns();
    build_sprites();
    for (s32 i = 0; i < 128 * 4; i++) OAM[i] = oamBuf[i];
    set_scroll();

    // Mode 0, all four layers and sprites on, sprite tiles in one row.
    REG_DISPCNT = (1 << 6) | (1 << 8) | (1 << 9) | (1 << 10) | (1 << 11) | (1 << 12);

    for (;;) {
        u16 now = ~REG_KEYINPUT & 0x3FF;
        pressed = now & ~held;
        held = now;
        if (pressed & KEY_SELECT) hints ^= 1;

        switch (state) {
        case S_TITLE:
            if (pressed & KEY_START) { state = S_PLAY; beep(0x700, 2); }
            break;
        case S_PLAY:
            if (pressed & KEY_START) { state = S_PAUSED; beep(0x600, 1); break; }
            update_kip();
            update_beetles();
            break;
        case S_PAUSED:
            if (pressed & KEY_START) state = S_PLAY;
            break;
        case S_SPLASH:
            if (--stateTimer == 0) {
                kx = checkX + (3 << SUB); ky = checkY; kvx = kvy = 0;
                heat = heatHeld = popped = 0;
                hurtTimer = 60; state = S_PLAY;
            }
            update_beetles();
            break;
        case S_GOAL:
            stateTimer++;
            if ((stateTimer & 31) == 0) spawn_fx(GOAL_X + 8, GOAL_Y + 8, 3, 3);
            if (stateTimer > 100 && (pressed & KEY_START)) { reset_game(); state = S_PLAY; }
            break;
        }
        update_fx();
        update_tune();
        update_camera();
        build_sprites();
        frames++;

        wait_vblank();
        for (s32 i = 0; i < 128 * 4; i++) OAM[i] = oamBuf[i];
        set_scroll();
        stream_columns();
        heat_palette();
        if ((frames & 7) == 0) ripple();
    }
}
