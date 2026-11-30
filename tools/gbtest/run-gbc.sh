#!/usr/bin/env bash
# Builds the GBC test runner and SameBoy's open-source GBC boot ROM, then tests
# Kip's Parlor: menus, a move against Kip, two linked consoles, and the Lab, for
# each of its four games.
# Needs: RGBDS (rgbasm/rgblink/rgbgfx) and a SameBoy source checkout (MIT, test-only).
#   SAMEBOY=/path/to/SameBoy RGBDS=/path/to/rgbds/ tools/gbtest/run-gbc.sh
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
: "${SAMEBOY:?set SAMEBOY to a SameBoy checkout}"
RGBDS="${RGBDS:-}"
out="$root/build/test"
mkdir -p "$out"

# SameBoy's own open-source GBC boot ROM (no Nintendo code, no logo check).
make -s -C "$SAMEBOY" RGBDS="$RGBDS" build/bin/BootROMs/cgb_boot.bin 2>/dev/null
boot="$SAMEBOY/build/bin/BootROMs/cgb_boot.bin"

gcc -std=gnu11 -O2 -w -DGB_INTERNAL -DGB_DISABLE_DEBUGGER -DGB_DISABLE_CHEATS \
  -DGB_DISABLE_CHEAT_SEARCH -DGB_DISABLE_REWIND -DGB_VERSION='"test"' -D_GNU_SOURCE \
  -I"$SAMEBOY/Core" "$here/gbctest.c" \
  $(ls "$SAMEBOY"/Core/*.c | grep -v -E '/(debugger|sm83_disassembler|symbol_hash|cheats|cheat_search|rewind)\.c$') \
  -lm -o "$out/gbctest"

make -s -C "$root/gbc/kips-parlor" RGBDS="$RGBDS"
rom="$root/gbc/kips-parlor/kips-parlor.gbc"
sym="$root/gbc/kips-parlor/kips-parlor.sym"

# addr NAME [OFFSET]: a variable's address (hex) from the linker's symbol file.
addr() {
  local a
  a=$(awk -v n="$1" '$2 == n { split($1, p, ":"); print p[2] }' "$sym")
  [ -n "$a" ] || { echo "unknown symbol $1" >&2; exit 1; }
  printf '%04X' $(( 16#$a + ${2:-0} ))
}
sq() { addr wBoard "$1"; }   # checkers square N (row * 8 + column)
# Every run starts on the title picture; Start on frame 286 opens the game menu
# (on both consoles in a link run), so the menu is up by frame 300.
run() {
  local frames=$1; shift
  if [ "${1:-}" = link ]; then
    shift
    "$out/gbctest" "$boot" "$rom" "$frames" link "press:286:T:2" "2.press:286:T:2" "$@"
  else
    "$out/gbctest" "$boot" "$rom" "$frames" "press:286:T:2" "$@"
  fi
}

# The title picture is up by frame 230 (after SameBoy's boot animation).
echo "== Run 1: title, menus, first move against Kip"
run 600 \
  "expect:230:$(addr hState):07" "shot:282:$out/parlor-splash.ppm" \
  "expect:300:$(addr hState):00" "shot:300:$out/parlor-title.ppm" \
  "press:320:A:2"  "expect:330:$(addr hState):01" "shot:340:$out/parlor-mode.ppm" \
  "press:360:A:2"  "expect:370:$(addr hState):03" "expect:370:$(addr wMoveCount):07" \
  "shot:380:$out/parlor-board.ppm" \
  "press:400:A:2"  "press:420:UR:2" "press:430:A:2" \
  "expect:435:$(sq 33):01" "expect:435:$(sq 40):00" "expect:435:$(addr wTurn):02" \
  "expect:520:$(addr wTurn):01" "shot:520:$out/parlor-kip-moved.ppm"

echo "== Run 2: two consoles over the link cable (1 hosts, 2 joins)"
run 720 link \
  "press:320:A:2" "press:340:D:2" "press:350:D:2" "press:360:A:2" \
  "2.press:320:A:2" "2.press:340:D:2" "2.press:350:D:2" "2.press:355:D:2" "2.press:365:A:2" \
  "expect:450:$(addr hLinkUp):01" "2.expect:450:$(addr hLinkUp):01" \
  "expect:450:$(addr hState):03" "2.expect:450:$(addr hState):03" \
  "press:470:A:2" "press:480:UR:2" "press:490:A:2" \
  "2.expect:560:$(sq 33):01" "2.expect:560:$(sq 40):00" "2.expect:560:$(addr wTurn):02" \
  "2.press:600:A:2" "2.press:610:UR:2" "2.press:620:A:2" \
  "expect:700:$(sq 30):02" "expect:700:$(addr wTurn):01" \
  "shot:710:$out/parlor-link-host.ppm" "2.shot:710:$out/parlor-link-guest.ppm"

echo "== Run 3: Lab, Kip plays both sides of Checkers; games must keep finishing"
run 12000 \
  "press:320:A:2" "press:340:S:2" "expect:350:$(addr wMode):04" \
  "expectnot:4000:$(addr wLabGames):00" "expectnot:12000:$(addr wLabGames):03" \
  "shot:4000:$out/parlor-lab.ppm"

# pick N [CONSOLE]: on the title screen, press Down N times to pick a game
# (1 Reversi, 2 Dots and boxes, 3 Four in a row). CONSOLE is "2." for console 2.
pick() {
  local i
  for i in $(seq 1 "$1"); do echo "${2:-}press:$((296 + i * 6)):D:2"; done
}
# The phase each game is in: wPTurn is whose turn it is (1 Red, 2 Gold).
turn=$(addr wPTurn)

for game in 1 2 3; do
  landed=410
  case $game in
    1) name=reversi
       # Red's first move: the cursor starts on square 19, which traps 27.
       mine="$(addr wRBoard 19):01 $(addr wRBoard 27):01"
       # Gold answers by moving left once to square 18, which takes 27 back.
       theirs="$(addr wRBoard 18):02 $(addr wRBoard 27):02"
       answer="L" ;;
    2) name=dots
       # Red draws line 12 (the top of the middle box) where the cursor starts.
       mine="$(addr wDLine 12):01"
       # Gold moves right to line 13 and draws it.
       theirs="$(addr wDLine 13):02"
       answer="R" ;;
    3) name=four
       # Red drops into the middle column: bottom row, spot 5 * 7 + 3 = 38.
       mine="$(addr wFBoard 38):01"
       # Gold drops on top of it: spot 4 * 7 + 3 = 31.
       theirs="$(addr wFBoard 31):02"
       answer=""
       # The disc takes about half a second to fall and bounce, so check later.
       landed=460 ;;
  esac
  expects() { local who=$1 at=$2; shift 2; local e; for e in "$@"; do echo "${who}expect:$at:$e"; done; }

  echo "== $name: a move against Kip"
  run 600 $(pick $game) "press:320:A:2" "press:360:A:2" \
    "expect:370:$(addr hState):0$((3 + game))" "shot:380:$out/parlor-$name.ppm" \
    "press:400:A:2" $(expects "" $landed $mine "$turn:02") \
    "expect:520:$turn:01" "shot:520:$out/parlor-$name-kip.ppm"

  echo "== $name: two consoles over the link cable"
  answerPress=""
  [ -n "$answer" ] && answerPress="2.press:600:$answer:2"
  run 720 link $(pick $game) $(pick $game 2.) \
    "press:320:A:2" "press:340:D:2" "press:350:D:2" "press:360:A:2" \
    "2.press:320:A:2" "2.press:340:D:2" "2.press:350:D:2" "2.press:355:D:2" "2.press:365:A:2" \
    "expect:450:$(addr hState):0$((3 + game))" "2.expect:450:$(addr hState):0$((3 + game))" \
    "press:470:A:2" $(expects 2. 560 $mine "$turn:02") \
    $answerPress "2.press:620:A:2" $(expects "" 700 $theirs "$turn:01") \
    "shot:710:$out/parlor-$name-link.ppm"

  echo "== $name: Lab, Kip plays both sides; games must keep finishing"
  run 4000 $(pick $game) "press:320:A:2" "press:340:S:2" \
    "expect:350:$(addr wMode):04" "expectnot:4000:$(addr wLabGames):00" \
    "shot:1500:$out/parlor-$name-lab.ppm"
done

for f in "$out"/parlor-*.ppm; do python3 "$here/ppm2png.py" "$f" "${f%.ppm}.png" 2; done
echo "All Kip's Parlor tests passed."
