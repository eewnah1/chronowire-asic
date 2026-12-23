; SPI mode-0 controller, MSB first.
; Pin map: 0=MOSI output, 1=MISO input, 2=SCLK output, 3=CS_N output.
; One host-supplied byte is transmitted while one byte is received and pushed back.
    oe 0x0d
    out 0x08         ; CS_N high, SCLK low
    ldi r2, 1        ; constant one
    ldi r5, 2        ; MISO mask
next:
    pop r0           ; transmit byte
    ldi r1, 8
    ldi r6, 0x80     ; moving MSB-first bit mask
    ldi r7, 0        ; receive accumulator
    out 0x00         ; CS_N low, SCLK low
    delay 15
bitloop:
    alu r3, r0, mov
    alu r3, r6, and
    jz r3, mosi0
    out 0x01         ; MOSI high, SCLK low
    jmp mosidone
mosi0:
    out 0x00
    nop              ; balance data-select paths
mosidone:
    delay 7          ; data setup, low-clock phase
    jz r3, clkhigh0
    out 0x05         ; SCLK high, MOSI high
    jmp clkhighdone
clkhigh0:
    out 0x04         ; SCLK high, MOSI low
    nop              ; balance clock-select paths
clkhighdone:
    delay 3
    in r3            ; sample MISO while SCLK is high
    alu r3, r5, and
    jz r3, rx0
    alu r7, r6, or
    jmp rxdone
rx0:
    nop              ; balance receive-bit paths
    nop
rxdone:
    delay 3
    alu r3, r0, mov
    alu r3, r6, and
    jz r3, clklow0
    out 0x01         ; SCLK low, MOSI high
    jmp clklowdone
clklow0:
    out 0x00         ; SCLK low, MOSI low
    nop
clklowdone:
    delay 3
    alu r6, r6, shr
    alu r1, r2, sub
    jnz r1, bitloop
    push r7
    delay 7
    out 0x08         ; CS_N high after final clock-low/hold phase
    delay 15
    jmp next
