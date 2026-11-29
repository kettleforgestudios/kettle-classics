; Kettle Link: reliable little messages over the GB/GBC link port.
;
; Shared by every Kettle Classics game that has two-player link play.
; The format is written up in shared/link/LINK.md.
;
; How it works, in short:
; - The link port swaps one byte at a time. The HOST drives the clock and swaps
;   one byte per frame (LinkTick). The GUEST waits with its next byte loaded and
;   reloads it every time a swap finishes (SerialHandler).
; - Bytes are grouped into 6-byte messages: SYNC, TYPE, SEQ, A, B, CHECK.
;   Between messages each side sends LINK_IDLE.
; - Every message except ACK must be confirmed with an ACK carrying its SEQ.
;   Until the ACK arrives the sender repeats the message once a second, so a
;   lost byte only costs time. Repeats are spotted by their SEQ and ignored.
; - Because each move is one tiny message, Kernelcade can carry the same messages
;   over a slow radio (LoRa) instead of a cable: it only has to pass whole
;   messages along. Nothing in a game depends on how fast the other side answers.
;
; A game uses it like this:
;   LinkStart (a = LINK_HOST or LINK_GUEST, b = game id), then call LinkTick every
;   frame. hLinkUp becomes 1 once both sides said HELLO for the same game.
;   LinkSend (a = type, b = A, c = B) queues a message.
;   When wLinkInFull is 1, wLinkInType/A/B hold a message; call LinkTake when done.

INCLUDE "hardware.inc"
INCLUDE "link.inc"

DEF RESEND_FRAMES EQU 60   ; repeat an unconfirmed message once a second
DEF QUEUE_SIZE    EQU 8    ; messages waiting to be sent (must be a power of 2)

SECTION "Link HRAM", HRAM
hLinkUp::     db   ; 1 = both sides are here and playing the same game

SECTION "Link state", WRAM0
wLinkRole::   db   ; LINK_OFF, LINK_HOST or LINK_GUEST
wLinkGame:    db   ; our game id (sent in HELLO, checked against the partner's)
wLinkError::  db   ; 1 = the partner is playing a different game or version
wLinkStopIn:  db   ; frames until the link switches itself off (0 = never)
wHelloAcked:  db   ; 1 = the partner confirmed our HELLO
wGotHello:    db   ; 1 = we received the partner's HELLO
; Sending
wTxBuf:       ds 6 ; the message being sent right now
wTxPos:       db   ; next byte of wTxBuf to send (6 = nothing in progress)
wTxSeq:       db   ; SEQ for the next new message
wPendActive:  db   ; 1 = a message is waiting for its ACK
wPendType:    db
wPendSeq:     db
wPendA:       db
wPendB:       db
wPendTimer:   db   ; frames until the waiting message is sent (again)
wAckOwed:     db   ; 1 = we must send an ACK
wAckSeq:      db   ; ...for this SEQ
wQueue:       ds QUEUE_SIZE * 3 ; type, A, B for each queued message
wQHead:       db   ; next slot to read
wQTail:       db   ; next slot to write
; Receiving
wRxBuf:       ds 5 ; TYPE, SEQ, A, B, CHECK of the message coming in
wRxPos:       db   ; 0 = waiting for SYNC, 1-5 = bytes received so far
wRxLastSeq:   db   ; SEQ of the last message we accepted (to drop repeats)
; Inbox: one received message for the game to read
wLinkInFull:: db
wLinkInType:: db
wLinkInA::    db
wLinkInB::    db

SECTION "Link code", ROM0

; LinkStart: begin linking. a = LINK_HOST or LINK_GUEST, b = game id.
LinkStart::
    di
    push af
    push bc
    ; clear every link variable
    ld hl, STARTOF("Link state")
    ld c, SIZEOF("Link state")
    xor a
.clear
    ld [hli], a
    dec c
    jr nz, .clear
    ldh [hLinkUp], a
    pop bc
    pop af
    ld [wLinkRole], a
    ld a, b
    ld [wLinkGame], a
    ld a, 6
    ld [wTxPos], a          ; nothing being sent yet
    ld a, 1
    ld [wTxSeq], a
    ; queue our HELLO: game id + format version
    ld a, [wLinkGame]
    ld b, a
    ld c, LINK_VERSION
    ld a, LT_HELLO
    call QueueMessage
    ; the guest gets its first byte ready and waits for the host's clock
    ld a, [wLinkRole]
    cp LINK_GUEST
    jr nz, .done
    ld a, LINK_IDLE
    ldh [rSB], a
    ld a, $80               ; start, outside clock
    ldh [rSC], a
.done
    reti                    ; = ei + ret

; LinkStop: switch the link off straight away.
LinkStop::
    xor a
    ld [wLinkRole], a
    ldh [hLinkUp], a
    ldh [rSC], a
    ret

; LinkStopLater: keep the link running for a frames (so a last message, like
; QUIT, has time to go out), then switch it off.
LinkStopLater::
    ld [wLinkStopIn], a
    ret

; LinkSend: queue a message. a = type, b = A, c = B.
; Returns carry set if the queue is full (the message was not queued).
LinkSend::
    di
    call QueueMessage
    reti

; LinkTake: the game has read the inbox; make room for the next message.
LinkTake::
    xor a
    ld [wLinkInFull], a
    ret

; LinkTick: call once per frame.
LinkTick::
    ld a, [wLinkRole]
    and a
    ret z
    ; switching off later?
    ld hl, wLinkStopIn
    ld a, [hl]
    and a
    jr z, .running
    dec [hl]
    jp z, LinkStop
.running
    ; count down to the next repeat of an unconfirmed message
    ld hl, wPendTimer
    ld a, [hl]
    and a
    jr z, .timerDone
    dec [hl]
.timerDone
    di
    call FeedPending
    ; the host starts one byte swap per frame, if the last one has finished
    ld a, [wLinkRole]
    cp LINK_HOST
    jr nz, .out
    ldh a, [rSC]
    bit 7, a
    jr nz, .out
    call GetTxByte
    ldh [rSB], a
    ld a, $81               ; start, we drive the clock (normal speed)
    ldh [rSC], a
.out
    ei
    ret

; SerialHandler: runs when a byte swap finishes (interrupt $58).
SerialHandler::
    push af
    push bc
    push de
    push hl
    ld a, [wLinkRole]
    and a
    jr z, .done
    ldh a, [rSB]
    call RxByte
    ld a, [wLinkRole]
    cp LINK_GUEST
    jr nz, .done
    ; the guest loads its next byte and waits for the host again
    call GetTxByte
    ldh [rSB], a
    ld a, $80
    ldh [rSC], a
.done
    pop hl
    pop de
    pop bc
    pop af
    reti

; ---------------------------------------------------------------------------
; Inside the link (interrupts are off whenever these run)

; QueueMessage: a = type, b = A, c = B. Carry set if the queue is full.
QueueMessage:
    ld e, a
    ld a, [wQTail]
    ld d, a
    inc a
    and QUEUE_SIZE - 1
    ld hl, wQHead
    cp [hl]
    jr z, .full             ; one slot always stays empty so full != empty
    ld [wQTail], a
    ld a, d                 ; slot * 3
    add a
    add d
    ld hl, wQueue
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ld [hl], e
    inc hl
    ld [hl], b
    inc hl
    ld [hl], c
    and a                   ; carry clear = queued
    ret
.full
    scf
    ret

; FeedPending: if nothing is waiting for an ACK, take the next queued message.
FeedPending:
    ld a, [wPendActive]
    and a
    ret nz
    ld a, [wQHead]
    ld d, a
    ld hl, wQTail
    cp [hl]
    ret z                   ; queue empty
    inc a
    and QUEUE_SIZE - 1
    ld [wQHead], a
    ld a, d
    add a
    add d
    ld hl, wQueue
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ld a, [hli]
    ld [wPendType], a
    ld a, [hli]
    ld [wPendA], a
    ld a, [hl]
    ld [wPendB], a
    ld hl, wTxSeq
    ld a, [hl]
    ld [wPendSeq], a
    inc a
    jr nz, .seqOk
    inc a                   ; skip SEQ 0 so it never looks like "nothing yet"
.seqOk
    ld [hl], a
    xor a
    ld [wPendTimer], a      ; send it as soon as possible
    inc a
    ld [wPendActive], a
    ret

; GetTxByte: returns in a the next byte to put on the wire.
GetTxByte:
    ld a, [wTxPos]
    cp 6
    jr c, .send
    ; the last message is finished. What next? An owed ACK comes first.
    ld a, [wAckOwed]
    and a
    jr z, .pending
    xor a
    ld [wAckOwed], a
    ld a, [wAckSeq]
    ld c, a
    ld b, LT_ACK
    ld d, 0
    ld e, 0
    call BuildFrame
    jr .start
.pending
    ld a, [wPendActive]
    and a
    jr z, .idle
    ld a, [wPendTimer]
    and a
    jr nz, .idle
    ld a, RESEND_FRAMES
    ld [wPendTimer], a
    ld a, [wPendType]
    ld b, a
    ld a, [wPendSeq]
    ld c, a
    ld a, [wPendA]
    ld d, a
    ld a, [wPendB]
    ld e, a
    call BuildFrame
    jr .start
.idle
    ld a, LINK_IDLE
    ret
.start
    xor a
.send
    ld e, a
    inc a
    ld [wTxPos], a
    ld d, 0
    ld hl, wTxBuf
    add hl, de
    ld a, [hl]
    ret

; BuildFrame: write a 6-byte message into wTxBuf. b = type, c = seq, d = A, e = B.
BuildFrame:
    ld hl, wTxBuf
    ld a, LINK_SYNC
    ld [hli], a
    ld a, b
    ld [hli], a
    ld a, c
    ld [hli], a
    ld a, d
    ld [hli], a
    ld a, e
    ld [hli], a
    ld a, b                 ; CHECK = (TYPE + SEQ + A + B) xor LINK_MIX
    add c
    add d
    add e
    xor LINK_MIX
    ld [hl], a
    ret

; RxByte: a = a byte that just arrived.
RxByte:
    ld b, a
    ld a, [wRxPos]
    and a
    jr nz, .inMessage
    ld a, b                 ; waiting for the start of a message
    cp LINK_SYNC
    ret nz
    ld a, 1
    ld [wRxPos], a
    ret
.inMessage
    ld e, a                 ; store byte number e (1-5) at wRxBuf + e - 1
    ld d, 0
    ld hl, wRxBuf - 1
    add hl, de
    ld [hl], b
    ld a, e
    inc a
    ld [wRxPos], a
    cp 6
    ret nz
    xor a                   ; message complete: start looking for the next SYNC
    ld [wRxPos], a
    ld hl, wRxBuf           ; check it arrived intact
    ld a, [hli]
    add [hl]
    inc hl
    add [hl]
    inc hl
    add [hl]
    inc hl
    xor LINK_MIX
    cp [hl]
    ret nz                  ; damaged: drop it, the sender will repeat it
    ; fall through

; HandleMessage: a complete, intact message is in wRxBuf.
HandleMessage:
    ld a, [wRxBuf]
    cp LT_ACK
    jr nz, .data
    ; an ACK: does it confirm the message we are waiting on?
    ld a, [wPendActive]
    and a
    ret z
    ld a, [wRxBuf + 1]
    ld b, a
    ld a, [wPendSeq]
    cp b
    ret nz
    xor a
    ld [wPendActive], a
    ld a, [wPendType]
    cp LT_HELLO
    ret nz
    ld a, 1
    ld [wHelloAcked], a
    jr CheckUp
.data
    cp LT_HELLO
    jr z, .hello
    ld a, [wRxBuf + 1]
    ld b, a
    ld a, [wRxLastSeq]
    cp b
    jr z, .ack              ; a repeat we already have: just confirm it again
    ld a, [wLinkInFull]
    and a
    ret nz                  ; inbox still full: don't confirm, it will be repeated
    ld a, b
    ld [wRxLastSeq], a
    ld a, [wRxBuf]
    ld [wLinkInType], a
    ld a, [wRxBuf + 2]
    ld [wLinkInA], a
    ld a, [wRxBuf + 3]
    ld [wLinkInB], a
    ld a, 1
    ld [wLinkInFull], a
.ack
    ld a, [wRxBuf + 1]
    ld [wAckSeq], a
    ld a, 1
    ld [wAckOwed], a
    ret
.hello
    ; same game and same format?
    ld a, [wRxBuf + 2]
    ld b, a
    ld a, [wLinkGame]
    cp b
    jr nz, .wrong
    ld a, [wRxBuf + 3]
    cp LINK_VERSION
    jr nz, .wrong
    ld a, [wRxBuf + 1]      ; a HELLO starts the partner's SEQ count afresh
    ld [wRxLastSeq], a
    ld a, 1
    ld [wGotHello], a
    call CheckUp
    jr .ack
.wrong
    ld a, 1
    ld [wLinkError], a
    ret

; CheckUp: the link is up once both HELLOs went through.
CheckUp:
    ld a, [wHelloAcked]
    and a
    ret z
    ld a, [wGotHello]
    and a
    ret z
    ld a, 1
    ldh [hLinkUp], a
    ret
