; UART 8N1 transmitter, LSB-first, pin 0.
; The default bit period is 32 core clocks. DELAY immediates are part of the
; timing contract: data-bit spacing is BIT_PERIOD-9, start spacing is BIT_PERIOD-5.
    out 0x01          ; idle high before enabling the pin
    oe 0x01
    ldi r2, 1         ; constant one for mask/subtract
next:
    pop r0            ; host-supplied byte
    ldi r1, 8         ; bit count
    out 0x00          ; start bit
    delay 27          ; 32 - 5 cycles to first data-bit drive
bitloop:
    alu r3, r0, mov
    alu r3, r2, and
    jz r3, bitzero
    out 0x01
    jmp bitoutdone
bitzero:
    out 0x00
    nop               ; balance high/low branch timing exactly
bitoutdone:
    delay 23          ; 32 - 9 cycles between adjacent data-bit drives
    alu r0, r0, shr
    alu r1, r2, sub
    jnz r1, bitloop
    nop               ; final bit-to-stop padding: branch-not-taken path is 3 cycles shorter
    nop
    nop
    out 0x01          ; stop bit / idle
    delay 27          ; preserve a full 32-cycle stop bit before back-to-back frames
    jmp next
