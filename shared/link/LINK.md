# Kettle Link: two-player message format

Shared by every Kettle Classics game with link play, starting with *Kip's Parlor* on GBC.
Code: `shared/link/link.asm` and `shared/link/link.inc` (RGBDS, GB and GBC).

The goal: every turn is **one tiny message**, so the same game works over a real link
cable, between two copies of Kernelcade, or over a slow radio (LoRa through a Meshtastic
radio) with Kernelcade passing the messages along. Games never depend on how quickly the
other side answers.

## On the wire

The link port swaps one byte at a time, in both directions at once.

- **Host** (the player who picks *Host*): drives the clock (`SC = $81`) and swaps one byte
  per frame, 60 bytes a second.
- **Guest**: waits with its next byte loaded (`SC = $80`) and reloads after every swap.
- Between messages both sides send `$00` (idle). A missing partner reads as `$FF`, which is
  ignored the same way.

## Messages

Every message is 6 bytes:

| Byte | Name | Meaning |
|---|---|---|
| 0 | SYNC | always `$4B` |
| 1 | TYPE | what kind of message (table below) |
| 2 | SEQ | message number, 1-255 (0 is never used) |
| 3 | A | first value |
| 4 | B | second value |
| 5 | CHECK | `(TYPE + SEQ + A + B) xor $5A`, lowest 8 bits |

| TYPE | Name | A | B |
|---|---|---|---|
| `$01` | HELLO | game id | format version (1) |
| `$02` | MOVE | game-specific | game-specific |
| `$03` | ACK | 0 | 0 (SEQ = the message being confirmed) |
| `$04` | QUIT | 0 | 0 |
| `$05` | REMATCH | reserved | reserved |

Game ids: 1 Checkers, 2 Reversi, 3 Dots and boxes, 4 Four in a row.

## Rules

1. Every message except ACK must be confirmed by an ACK with the same SEQ.
2. Until its ACK arrives, a message is sent again once a second. Only one message is
   waiting for an ACK at a time; later ones queue behind it (8 deep).
3. A message whose SEQ matches the last one accepted is a repeat: confirm it again, ignore it.
4. A message with a bad CHECK is dropped without an answer; the sender will repeat it.
5. If the game hasn't read the last message yet, a new one is not confirmed (it will be
   repeated), so nothing is ever lost.
6. A HELLO resets the partner's SEQ count. The link is "up" once our HELLO was confirmed
   and the partner's HELLO arrived with the same game id and version. A different game id
   or version is an error ("different game").

## Moves per game

| Game | A | B |
|---|---|---|
| Checkers | from square 0-63 | to square 0-63, plus `$80` if the same player jumps again |
| Reversi | square 0-63 (row * 8 + column). A pass sends nothing: both sides see there is no move | 0 |
| Dots and boxes | line 0-59 (0-29 across, row * 5 + column; 30-59 up and down, 30 + row * 6 + column) | 0 |
| Four in a row | column 0-6 | 0 |

Checkers squares count row by row from the top-left of the Red player's view
(`row * 8 + column`; Gold starts on rows 0-2, Red on rows 5-7). A multi-jump is sent as
one MOVE per hop. The receiver checks every move against its own list of legal moves.

## Notes for Kernelcade's bridge (separate repo)

- Treat the link port like a cable that may be very slow. For the host, answer each clock
  with the next queued byte from the partner, or `$00` if there is none. For the guest,
  clock in each byte that arrives from the partner.
- Only whole, valid messages need to cross the radio. Idle bytes can be dropped and
  messages can be grouped. Repeats are harmless (rule 3).
- Over LoRa, a message plus its ACK is 12 bytes; a whole game of checkers is about a
  kilobyte.
