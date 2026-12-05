#!/usr/bin/env bash
# Builds the gbtest runner and SameBoy's open-source boot ROM, then tests Kernel Drop.
# Needs: RGBDS (rgbasm/rgblink) and a SameBoy source checkout (MIT, test-only, never bundled).
#   SAMEBOY=/path/to/SameBoy RGBDS=/path/to/rgbds/ tools/gbtest/run.sh
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
: "${SAMEBOY:?set SAMEBOY to a SameBoy checkout}"
RGBDS="${RGBDS:-}"
out="$root/build/test"
mkdir -p "$out"
rm -f "$out"/*.ppm "$out"/*.png

# SameBoy's own open-source DMG boot ROM (no Nintendo code).
(cd "$SAMEBOY/BootROMs" && "${RGBDS}rgbasm" -o "$out/dmg_boot.o" dmg_boot.asm \
  && "${RGBDS}rgblink" -x -o "$out/dmg_boot.bin" "$out/dmg_boot.o")

# Test runner linked against SameBoy's core.
gcc -std=gnu11 -O2 -w -DGB_INTERNAL -DGB_DISABLE_DEBUGGER -DGB_DISABLE_CHEATS \
  -DGB_DISABLE_CHEAT_SEARCH -DGB_DISABLE_REWIND -DGB_VERSION='"test"' -D_GNU_SOURCE \
  -I"$SAMEBOY/Core" "$here/gbtest.c" \
  $(ls "$SAMEBOY"/Core/*.c | grep -v -E '/(debugger|sm83_disassembler|symbol_hash|cheats|cheat_search|rewind)\.c$') \
  -lm -o "$out/gbtest"

rom="$root/pocket/kernel-drop/kernel-drop.gb"
sym="$root/pocket/kernel-drop/kernel-drop.sym"

# addr NAME [OFFSET]: a variable's address (hex), looked up in the symbol file
# the linker writes, so the tests keep working when variables move around.
addr() {
  local a
  a=$(awk -v n="$1" '$2 == n { split($1, p, ":"); print p[2] }' "$sym")
  [ -n "$a" ] || { echo "unknown symbol $1" >&2; exit 1; }
  printf '%04X' $(( 16#$a + ${2:-0} ))
}
tip() { addr wTips $(( 8 * $1 + ${2:-0} )); }   # tip N, byte OFFSET (0 state, 1 piece, 2 water)
bug() { addr wBugs $(( 8 * $1 + ${2:-0} )); }   # bug N, byte OFFSET (0 state 1 x 2 row 3 piece 4 timer 7 goal x)
run() { "$out/gbtest" "$out/dmg_boot.bin" "$rom" "$@"; }

# Every run boots to the title; the title is ready by frame 200.
# A Story stage shows its name for 2 seconds; pressing Start skips that.
# The cloud starts right above the seed, so pressing A waters it.
water() { # water FROM TO: press A every 8 frames (as fast as single drops go)
  local f; for (( f = $1; f < $2; f += 8 )); do printf 'press:%d:A:2 ' "$f"; done
}

echo "== Run 1: title, menu, stage intro, cloud and rain controls, pause"
run 600 \
  "expect:200:$(addr wBootMarker):42" "expect:200:$(addr wGameState):00" \
  "shot:200:$out/kernel-drop-title.ppm" \
  "press:210:A:3"   "expectnot:213:$(addr wHopTimer):00" \
  "press:220:D:2"   "expect:225:$(addr wMenu):01" \
  "press:230:U:2"   "expect:235:$(addr wMenu):00" \
  "press:240:T:2"   "expect:245:$(addr wGameState):01" "expectnot:245:$(addr wIntroTimer):00" \
  "expect:245:$(addr wTarget):10" "expect:245:$(addr wHeight):01" "expect:245:$(addr wCellCount):01" \
  "expect:245:$(addr wPanelY):78" \
  "shot:250:$out/kernel-drop-intro.ppm" \
  "expect:365:$(addr wIntroTimer):00" "expect:366:$(addr wPanelY):88" "expectnot:380:$(addr wMusicTimer):00" \
  "press:370:R:30"  "expectnot:405:$(addr wCloudX):40" \
  "press:410:A:2"   "expectnot:413:$(addr wActiveDrops):00" \
  "shot:416:$out/kernel-drop-rain.ppm" \
  "press:420:U:10"  "expectnot:435:$(addr wCloudY):18" \
  "press:450:B:60"  "expectnot:505:$(addr wTiredTimer):00" \
  "shot:490:$out/kernel-drop-pour.ppm" \
  "press:530:S:2"   "expect:535:$(addr wMoistureView):01" \
  "press:550:T:2"   "expect:555:$(addr wPaused):01" "expect:555:$(addr wPanelY):78" \
  "shot:560:$out/kernel-drop-pause.ppm" \
  "press:570:T:2"   "expect:575:$(addr wPaused):00" "expect:575:$(addr wPanelY):88"

echo "== Run 2: water the seed: it grows, and the drops land on the bud"
run 900 \
  "press:200:T:2" "press:210:T:2" $(water 220 900) \
  "expect:300:$(addr wSfxQueue):00" "expectnot:300:FF26:70" \
  "wav:$out/kernel-drop-sound.wav" \
  "expectnot:400:$(addr wHeight):01" "expectnot:400:$(addr wCellCount):01" \
  "expect:600:$(addr wGameOver):00" "expect:600:$(tip 0):01" \
  "shot:600:$out/kernel-drop-grow.ppm"

echo "== Run 3: no water: the bud droops, then wilts, and the stage is lost"
run 1150 \
  "press:200:T:2" "press:210:T:2" \
  "expect:700:$(tip 0):01" "expect:850:$(tip 0 2):00" "expect:850:$(tip 0 7):01" \
  "shot:850:$out/kernel-drop-thirsty.ppm" \
  "expect:1140:$(tip 0):02" "expect:1140:$(addr wGameOver):01" "expect:1140:$(addr wResult):00" \
  "shot:1140:$out/kernel-drop-result.ppm" \
  "press:1142:T:2" "expect:1147:$(addr wGameOver):00" "expect:1147:$(tip 0):01"

echo "== Run 4: tall enough: the stage is cleared, and no bites shakes the screen"
run 250 \
  "press:200:T:2" "press:210:T:2" \
  "poke:220:$(addr wHeight):10" \
  "expect:225:$(addr wGameOver):01" "expect:225:$(addr wResult):01" "expectnot:225:$(addr wShake):00" \
  "shot:226:$out/kernel-drop-shake.ppm" "expect:248:$(addr wShake):00"

# Jumping ahead: poke "round over, cleared" into memory, then press Start.
skip_to() { # skip_to FRAME STAGE_BEFORE: at FRAME, pretend stage STAGE_BEFORE was cleared
  echo "poke:$1:$(addr wStage):$2 poke:$1:$(addr wResult):01 poke:$1:$(addr wGameOver):01 press:$(( $1 + 5 )):T:2"
}

echo "== Run 5: Story stages with the sun, wind and bugs; Kip's corn; the ending"
run 1300 \
  "press:200:T:2" "press:210:T:2" \
  $(skip_to 220 00) \
  "expect:230:$(addr wStage):01" "expect:230:$(addr wStageFlags):01" "expect:230:$(addr wTarget):16" \
  "press:240:T:2" "expect:560:$(addr wSunOut):01" "shot:560:$out/kernel-drop-sunny.ppm" \
  $(skip_to 570 01) \
  "expect:580:$(addr wStageFlags):02" "shot:582:$out/kernel-drop-windy-intro.ppm" \
  "press:590:T:2" "expectnot:600:$(addr wWind):00" \
  "press:600:A:2" "shot:612:$out/kernel-drop-windy.ppm" \
  $(skip_to 620 02) \
  "expect:630:$(addr wStageFlags):04" \
  "press:640:T:2" $(water 645 1000) \
  "expect:700:$(bug 0):00" "expect:840:$(bug 0):01" \
  "shot:840:$out/kernel-drop-bug.ppm" \
  $(skip_to 1010 04) \
  "expect:1020:$(addr wKipStage):01" "expect:1020:$(addr wTarget):2C" "expect:1020:$(addr wStageFlags):07" \
  "shot:1022:$out/kernel-drop-kip-stage.ppm" \
  "press:1030:T:2" $(water 1035 1200) \
  "poke:1200:$(addr wTarget):01" "expect:1205:$(addr wResult):01" "expectnot:1205:$(addr wShake):00" \
  "shot:1230:$out/kernel-drop-kip-corn.ppm" \
  "press:1240:T:2" "expect:1245:$(addr wGameState):02" "shot:1260:$out/kernel-drop-ending.ppm" \
  "press:1270:T:2" "expect:1275:$(addr wGameState):00"

echo "== Run 6: a bug bites through the stem: the top falls off; a splash knocks a bug off"
run 1200 \
  "press:200:T:2" "press:210:T:2" $(water 220 700) \
  "poke:760:$(addr wStageFlags):04" \
  "poke:760:$(bug 0 2):3B" "poke:760:$(bug 0 3):02" "poke:760:$(bug 0 4):01" \
  "poke:760:$(bug 0 1):40" "poke:760:$(bug 0 7):40" "poke:760:$(bug 0):02" \
  "expect:759:$(addr wLost):00" \
  "expectnot:770:$(addr wLost):00" "expect:770:$(bug 0):03" "expect:770:$(tip 0):01" \
  "shot:772:$out/kernel-drop-bite.ppm" \
  "poke:800:$(bug 0 4):FF" \
  "poke:900:$(bug 0 2):39" "poke:900:$(bug 0 3):01" "poke:900:$(bug 0 1):40" "poke:900:$(bug 0 7):40" \
  "poke:900:$(bug 0 4):FF" "poke:900:$(bug 0):01" \
  $(water 905 1000) "expect:960:$(bug 0):04" "shot:950:$out/kernel-drop-splash.ppm"

echo "== Run 7: the plant wanders sideways now and then, but never splits (one bud only)"
run 1000 \
  "press:200:T:2" "press:210:T:2" \
  "poke:215:$(addr wWanderOdds):10" "poke:215:$(addr wWanderLen):03" \
  $(water 220 1000) \
  "expectnot:999:$(tip 0 4):00" "expect:999:$(tip 1):00" "expect:999:$(tip 2):00" "expect:999:$(tip 3):00" \
  "press:900:S:2" "shot:990:$out/kernel-drop-wander.ppm"

echo "== Run 8: the screen scrolls up with the plant (and draws the rows coming in)"
run 500 \
  "press:200:T:2" "press:210:T:2" \
  "expect:215:$(addr wCamRow):2F" \
  "poke:220:$(addr wTopRow):1E" \
  "expect:400:$(addr wCamRow):17" "shot:400:$out/kernel-drop-scroll.ppm"

echo "== Run 9: Endless mode; game over keeps the high score (saved to the cartridge)"
rm -f "$out/kernel-drop.sav"   # start from a blank save chip
run 320 "battery:$out/kernel-drop.sav" \
  "press:210:D:2" "press:220:T:2" \
  "expect:225:$(addr wMode):01" "expect:225:$(addr wTarget):10" "expect:225:$(addr wStage):00" \
  "press:235:T:2" \
  "poke:245:$(addr wGameOver):01" "poke:245:$(addr wResult):01" "press:250:T:2" \
  "expect:255:$(addr wStage):01" "expect:255:$(addr wTarget):14" "shot:260:$out/kernel-drop-endless.ppm" \
  "press:265:T:2" \
  "poke:275:$(addr wGameOver):01" "poke:275:$(addr wResult):00" "poke:275:$(addr wScore):12" \
  "press:280:T:2" \
  "expect:285:$(addr wGameState):00" "expect:285:$(addr wHiScore):12" \
  "shot:300:$out/kernel-drop-hiscore.ppm"

echo "== Run 9b: switch on again: the high score comes back from the save"
run 210 "battery:$out/kernel-drop.sav" \
  "expect:200:$(addr wHiScore):12" "expect:200:$(addr wGameState):00"

echo "== Run 10: Lab mode (hold Select, press Start), every page"
run 450 \
  "press:200:S:40" "press:210:T:2" "expect:215:$(addr wGameState):03" \
  "press:220:AB:20" "shot:230:$out/kernel-drop-lab-buttons.ppm" \
  "press:250:ST:2" "expect:255:$(addr wLabPage):01" \
  "press:260:R:2" "expect:265:$(addr wLabSel):01" \
  "press:270:A:2" "expectnot:275:$(addr wTuneTimer):00" \
  "shot:275:$out/kernel-drop-lab-sound.ppm" \
  "press:290:ST:2" "expect:295:$(addr wLabPage):02" \
  "press:300:A:2" "expect:305:$(addr wLabWindow):01" \
  "press:310:D:20" "shot:335:$out/kernel-drop-lab-sprites.ppm" \
  "press:350:ST:2" "expect:355:$(addr wLabPage):03" \
  "shot:420:$out/kernel-drop-lab-timer.ppm" "expectnot:420:$(addr wLabFrames):00" \
  "press:430:ST:2" "expect:435:$(addr wGameState):00"

for ppm in "$out"/*.ppm; do
  python3 "$here/ppm2png.py" "$ppm" "${ppm%.ppm}.png" 3
done
echo "Screenshots: $out/*.png"
