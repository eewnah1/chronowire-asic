; WS2812/NeoPixel transmit demonstration. Sends three host-supplied bytes in
; GRB order, MSB first, on pin 0, then holds the line low for a reset latch.
; Nominal timing at the 20 ns core-clock period: zero is about 400 ns high /
; 800 ns low; one is about 800 ns high / 400 ns low.
    out 0x00
    oe 0x01
    ldi r2, 1         ; constant one
next:
    ldi r5, 3         ; GRB byte count
byte:
    pop r0
    ldi r1, 8
    ldi r6, 0x80
bitloop:
    alu r3, r0, mov
    alu r3, r6, and
    jz r3, bit0
    out 0x01          ; one: long-high pulse
    delay 36
    out 0x00
    delay 15
    jmp bitdone
bit0:
    out 0x01          ; zero: short-high pulse
    delay 16
    out 0x00
    delay 30
    nop               ; balance control-flow overhead with the one path
bitdone:
    alu r6, r6, shr
    alu r1, r2, sub
    jnz r1, bitloop
    alu r5, r2, sub
    jnz r5, byte
    delay 2499        ; reset/latch low time: about 50 us
    jmp next
