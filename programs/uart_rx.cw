; UART 8N1 receiver, LSB-first, input pin 1.
; Samples once per 32-core-clock bit cell, near the center of each data bit.
    oe 0x00          ; input-only
    ldi r2, 1        ; constant one
    ldi r5, 2        ; pin-1 mask
initbyte:
    ldi r0, 0        ; byte accumulator
    ldi r1, 8        ; bit count
    ldi r4, 1        ; moving data-bit mask
wait_start:
    wait 1, 1        ; idle high
    wait 1, 0        ; start-bit falling edge
    delay 46         ; center of first data bit, accounting for sample pipeline
sampleloop:
    in r3
    alu r3, r5, and
    jz r3, bitlow
    alu r0, r4, or
    jmp sampledone
bitlow:
    nop              ; balance high/low branch timing exactly
    nop
sampledone:
    delay 23         ; 32 - 9 cycles between adjacent samples
    alu r4, r4, shl
    alu r1, r2, sub
    jnz r1, sampleloop
    push r0
    jmp initbyte
