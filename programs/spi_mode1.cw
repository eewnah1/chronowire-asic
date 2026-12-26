; SPI mode-1 controller, MSB first (CPOL=0, CPHA=1).
; Pin map: 0=MOSI output, 1=MISO input, 2=SCLK output, 3=CS_N output.
; Rising edges change data; falling edges sample data.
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
    alu r4, r3, mov  ; preserve transmit-bit selection while sampling
    jz r4, clkhigh0
    out 0x05         ; rising change edge, MOSI high
    jmp clkhighdone
clkhigh0:
    out 0x04         ; rising change edge, MOSI low
    nop              ; balance data-select paths
clkhighdone:
    delay 7          ; high-clock phase; target updates MISO after rising edge
    jz r4, clklow0
    out 0x01         ; falling sample edge, MOSI high
    jmp clklowdone
clklow0:
    out 0x00         ; falling sample edge, MOSI low
    nop
clklowdone:
    in r3            ; sample MISO immediately after the falling edge
    alu r3, r5, and
    jz r3, rx0
    alu r7, r6, or
    jmp rxdone
rx0:
    nop              ; balance receive-bit paths
    nop
rxdone:
    delay 11         ; low-clock hold/setup phase
    alu r6, r6, shr
    alu r1, r2, sub
    jnz r1, bitloop
    push r7
    delay 7
    out 0x08         ; CS_N high with SCLK returned to idle low
    delay 15
    jmp next
