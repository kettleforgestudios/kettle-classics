// gbctest: headless test runner for our GBC games, with optional link play.
// Runs one or two GBCs in the SameBoy core (MIT, fetched at test time, never
// bundled), presses buttons on given frames, saves screenshots and checks memory.
// With "link", two consoles run side by side joined by a virtual link cable.
//
// Usage:
//   gbctest <cgb_boot.bin> <game.gbc> <frames> [link] [actions...]
// Actions (same as gbtest; put "2." in front to aim one at the second console):
//   press:<frame>:<buttons>:<count>   buttons: any of A B S(elect) T(start) U D L R
//   shot:<frame>:<file.ppm>
//   expect:<frame>:<addr hex>:<byte hex>
//   expectnot:<frame>:<addr hex>:<byte hex>
//   poke:<frame>:<addr hex>:<byte hex>
// Exit code 0 = all expectations passed.
#include "gb.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static GB_gameboy_t *gbs[2];
static uint32_t pixels[2][256 * 224];
static bool bitOut[2];   // the bit each console last put on the cable

// Link cable: when one console clocks a bit, it swaps bits with the other.
// (Same wiring as SameBoy's own two-player libretro core.)
static void start0(GB_gameboy_t *gb, bool bit) { (void)gb; bitOut[0] = bit; }
static void start1(GB_gameboy_t *gb, bool bit) { (void)gb; bitOut[1] = bit; }
static bool end0(GB_gameboy_t *gb) {
    (void)gb;
    bool in = GB_serial_get_data_bit(gbs[1]);
    GB_serial_set_data_bit(gbs[1], bitOut[0]);
    return in;
}
static bool end1(GB_gameboy_t *gb) {
    (void)gb;
    bool in = GB_serial_get_data_bit(gbs[0]);
    GB_serial_set_data_bit(gbs[0], bitOut[1]);
    return in;
}

static uint32_t rgb(GB_gameboy_t *gb, uint8_t r, uint8_t g, uint8_t b) {
    (void)gb;
    return ((uint32_t)r << 16) | ((uint32_t)g << 8) | b;
}

static uint8_t *readFile(const char *path, size_t *size) {
    FILE *f = fopen(path, "rb");
    if (!f) { perror(path); exit(2); }
    fseek(f, 0, SEEK_END);
    *size = (size_t)ftell(f);
    fseek(f, 0, SEEK_SET);
    uint8_t *data = malloc(*size);
    if (fread(data, 1, *size, f) != *size) { perror(path); exit(2); }
    fclose(f);
    return data;
}

static void savePpm(int n, const char *path) {
    unsigned w = GB_get_screen_width(gbs[n]), h = GB_get_screen_height(gbs[n]);
    FILE *f = fopen(path, "wb");
    if (!f) { perror(path); exit(2); }
    fprintf(f, "P6\n%u %u\n255\n", w, h);
    for (unsigned i = 0; i < w * h; i++) {
        uint32_t p = pixels[n][i];
        uint8_t px[3] = { p >> 16, p >> 8, p };
        fwrite(px, 1, 3, f);
    }
    fclose(f);
}

static void setButtons(GB_gameboy_t *gb, const char *spec, bool down) {
    for (const char *c = spec; *c; c++) {
        GB_key_t key;
        switch (*c) {
            case 'A': key = GB_KEY_A; break;
            case 'B': key = GB_KEY_B; break;
            case 'S': key = GB_KEY_SELECT; break;
            case 'T': key = GB_KEY_START; break;
            case 'U': key = GB_KEY_UP; break;
            case 'D': key = GB_KEY_DOWN; break;
            case 'L': key = GB_KEY_LEFT; break;
            case 'R': key = GB_KEY_RIGHT; break;
            default: continue;
        }
        GB_set_key_state(gb, key, down);
    }
}

// which console an action is for: "2.xxx" = the second, otherwise the first
static const char *target(const char *arg, int *n) {
    if (strncmp(arg, "2.", 2) == 0) { *n = 1; return arg + 2; }
    *n = 0;
    return arg;
}

int main(int argc, char **argv) {
    if (argc < 4) {
        fprintf(stderr, "usage: gbctest <cgb_boot.bin> <game.gbc> <frames> [link] [actions...]\n");
        return 2;
    }
    size_t bootSize, romSize;
    uint8_t *boot = readFile(argv[1], &bootSize);
    uint8_t *rom = readFile(argv[2], &romSize);
    int frames = atoi(argv[3]);
    int first = 4, count = 1;
    if (argc > 4 && strcmp(argv[4], "link") == 0) { count = 2; first = 5; }

    for (int n = 0; n < count; n++) {
        gbs[n] = GB_init(GB_alloc(), GB_MODEL_CGB_E);
        GB_set_rgb_encode_callback(gbs[n], rgb);
        GB_set_pixels_output(gbs[n], pixels[n]);
        GB_load_boot_rom_from_buffer(gbs[n], boot, bootSize);
        GB_load_rom_from_buffer(gbs[n], rom, romSize);
        GB_reset(gbs[n]);
    }
    if (count == 2) {
        GB_set_serial_transfer_bit_start_callback(gbs[0], start0);
        GB_set_serial_transfer_bit_end_callback(gbs[0], end0);
        GB_set_serial_transfer_bit_start_callback(gbs[1], start1);
        GB_set_serial_transfer_bit_end_callback(gbs[1], end1);
    }

    int failures = 0;
    for (int frame = 1; frame <= frames; frame++) {
        for (int i = first; i < argc; i++) {
            int n, start, len;
            char buttons[16];
            const char *a = target(argv[i], &n);
            if (n >= count) continue;
            if (sscanf(a, "press:%d:%15[^:]:%d", &start, buttons, &len) == 3) {
                if (frame == start) setButtons(gbs[n], buttons, true);
                if (frame == start + len) setButtons(gbs[n], buttons, false);
            }
        }
        // Run both consoles for one frame, in small slices so the cable stays in step.
        if (count == 1) {
            GB_run_frame(gbs[0]);
        } else {
            uint64_t t0 = 0, t1 = 0, goal = 70224ull * 8; // one frame, roughly
            while (t0 < goal || t1 < goal) {
                if (t0 <= t1) t0 += GB_run(gbs[0]); else t1 += GB_run(gbs[1]);
            }
        }
        for (int i = first; i < argc; i++) {
            int n, at, addr, value;
            char path[256];
            const char *a = target(argv[i], &n);
            if (n >= count) continue;
            if (sscanf(a, "shot:%d:%255s", &at, path) == 2 && at == frame) {
                savePpm(n, path);
                printf("frame %d: console %d saved %s\n", frame, n + 1, path);
            } else if (sscanf(a, "expect:%d:%x:%x", &at, &addr, &value) == 3 && at == frame) {
                uint8_t got = GB_safe_read_memory(gbs[n], (uint16_t)addr);
                bool ok = got == value;
                printf("frame %d: console %d [%04X] = %02X, expected %02X: %s\n", frame, n + 1, addr, got, value, ok ? "PASS" : "FAIL");
                failures += !ok;
            } else if (sscanf(a, "expectnot:%d:%x:%x", &at, &addr, &value) == 3 && at == frame) {
                uint8_t got = GB_safe_read_memory(gbs[n], (uint16_t)addr);
                bool ok = got != value;
                printf("frame %d: console %d [%04X] = %02X, expected not %02X: %s\n", frame, n + 1, addr, got, value, ok ? "PASS" : "FAIL");
                failures += !ok;
            } else if (sscanf(a, "poke:%d:%x:%x", &at, &addr, &value) == 3 && at == frame) {
                GB_write_memory(gbs[n], (uint16_t)addr, (uint8_t)value);
                printf("frame %d: console %d poke [%04X] = %02X\n", frame, n + 1, addr, value);
            }
        }
    }
    for (int n = 0; n < count; n++) { GB_free(gbs[n]); free(gbs[n]); }
    free(boot);
    free(rom);
    printf("%s (%d failure%s)\n", failures ? "FAILED" : "ALL PASSED", failures, failures == 1 ? "" : "s");
    return failures ? 1 : 0;
}
