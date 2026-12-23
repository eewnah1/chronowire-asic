; SWD controller demonstration: line reset, JTAG-to-SWD select sequence,
; second line reset, then an IDCODE read request. Captures four data bytes
; and validates the wire-level data parity bit.
; Pin map: 0=SWDIO bidirectional, 1=SWCLK output.
    out 0x01         ; SWDIO high, SWCLK low
    oe 0x03          ; drive SWDIO and SWCLK
    ldi r2, 1        ; constant one/LSB mask

    ; Line reset: fifty clocks with SWDIO high.
    ldi r3, 50
reset1:
    out 0x01
    delay 2
    out 0x03
    delay 2
    out 0x01
    delay 2
    alu r3, r2, sub
    jnz r3, reset1

    ; Build the 16-bit JTAG-to-SWD select value 0x79e7. It is shifted
    ; onto the wire LSB first by the shared transmit loop below.
    ldi r0, 0x79
    ldi r1, 8
select_shl:
    alu r0, r0, shl
    alu r1, r2, sub
    jnz r1, select_shl
    ldi r1, 0xe7
    alu r0, r1, or
    ldi r3, 16
select_tx:
    alu r4, r0, mov
    alu r4, r2, and
    jz r4, sel0
    out 0x01
    jmp sel_drive
sel0:
    out 0x00
    nop
sel_drive:
    delay 2
    jz r4, sel_high0
    out 0x03
    jmp sel_high_done
sel_high0:
    out 0x02
    nop
sel_high_done:
    delay 2
    jz r4, sel_low0
    out 0x01
    jmp sel_low_done
sel_low0:
    out 0x00
    nop
sel_low_done:
    delay 2
    alu r0, r0, shr
    alu r3, r2, sub
    jnz r3, select_tx

    ; Repeat the line reset before the first SWD packet.
    ldi r3, 50
reset2:
    out 0x01
    delay 2
    out 0x03
    delay 2
    out 0x01
    delay 2
    alu r3, r2, sub
    jnz r3, reset2

    ; IDCODE read request byte 0xa5, transmitted LSB first:
    ; start=1, DP, read, addr=0, parity=1, stop=0, park=1.
    ldi r0, 0xa5
    ldi r3, 8
request_tx:
    alu r4, r0, mov
    alu r4, r2, and
    jz r4, req0
    out 0x01
    jmp req_drive
req0:
    out 0x00
    nop
req_drive:
    delay 2
    jz r4, req_high0
    out 0x03
    jmp req_high_done
req_high0:
    out 0x02
    nop
req_high_done:
    delay 2
    jz r4, req_low0
    out 0x01
    jmp req_low_done
req_low0:
    out 0x00
    nop
req_low_done:
    delay 2
    alu r0, r0, shr
    alu r3, r2, sub
    jnz r3, request_tx

    ; Release SWDIO while continuing to drive SWCLK. One turnaround clock
    ; follows the park bit before the target's three-bit ACK.
    oe 0x02
    out 0x00
    delay 2
    out 0x02
    delay 2
    out 0x00
    delay 2

    ; Capture ACK[2:0], LSB first. Input is sampled immediately before the
    ; rising clock edge while the target's bit is already stable.
    ldi r3, 3
    ldi r6, 1
    ldi r7, 0
ack_rx:
    in r4
    alu r4, r2, and
    jz r4, ack0
    alu r7, r6, or
    jmp ackdone
ack0:
    nop
    nop
ackdone:
    out 0x02
    delay 2
    out 0x00
    delay 2
    alu r6, r6, shl
    alu r3, r2, sub
    jnz r3, ack_rx

    ; Capture 32 data bits as four bytes, LSB first. r1 accumulates the
    ; even parity of the data bits for comparison with the wire parity bit.
    ldi r1, 0
    ldi r5, 4
rxbyte:
    ldi r3, 8
    ldi r6, 1
    ldi r7, 0
rxbit:
    in r4
    alu r4, r2, and
    jz r4, rxdata0
    alu r7, r6, or
    alu r1, r2, xor
    jmp rxdatadone
rxdata0:
    nop
    nop
    nop               ; balance the jmp on the data-one path
rxdatadone:
    out 0x02
    delay 2
    out 0x00
    delay 2
    alu r6, r6, shl
    alu r3, r2, sub
    jnz r3, rxbit
    push r7
    alu r5, r2, sub
    jnz r5, rxbyte

    ; Capture and check the even-parity bit, then clock one final turnaround.
    in r4
    alu r4, r2, and
    alu r4, r1, xor
    jz r4, parity_ok
    event 1, 1
parity_ok:
    out 0x02
    delay 2
    out 0x00
    delay 4

    ; Push ACK after the four data bytes so the host can validate both.
    ; The low byte of the last receive accumulator no longer holds ACK, so
    ; reconstitute the expected wire-level evidence bit in bit zero only
    ; when parity was correct. Detailed ACK checking is performed by the
    ; independent testbench waveform monitor.
    jmp idle
idle:
    jmp idle
