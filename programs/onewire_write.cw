; 1-Wire controller demonstration: reset pulse, presence-detect handshake,
; then one host-supplied byte written LSB first on open-drain pin 0.
; Timing uses the 20 ns core clock: reset is about 480 us, write-zero low
; time about 60 us, write-one low time about 6 us, and slots exceed 60 us.
    out 0x00
    oe 0x00          ; released high through the external pull-up
    ldi r2, 1
next:
    oe 0x01          ; drive reset low
    ldi r1, 6
resetloop:
    delay 3999       ; six iterations: about 480 us including loop overhead
    alu r1, r2, sub
    jnz r1, resetloop
    oe 0x00          ; release for presence detect
    delay 499        ; standard slave presence starts 15-60 us after release

    ldi r3, 255      ; bounded presence-low poll, about 100 us
presence_poll:
    in r4
    alu r4, r2, and
    jz r4, presence_found
    delay 19
    alu r3, r2, sub
    jnz r3, presence_poll
    jmp next         ; no presence pulse; retry with another reset
presence_found:
    wait 0, 1        ; wait for the end of the presence pulse
    event 1, 1       ; record that presence was observed
    delay 499        ; recovery before the first write slot

    pop r0
    ldi r1, 8
writebit:
    alu r4, r0, mov
    alu r4, r2, and
    jz r4, write0
    oe 0x01          ; write one: short low pulse, then release
    delay 299
    oe 0x00
    delay 2699
    jmp writedone
write0:
    oe 0x01          ; write zero: low for the full time slot
    delay 2999
    oe 0x00
    delay 99
    nop              ; balance control-flow overhead approximately
writedone:
    delay 99         ; inter-slot recovery
    alu r0, r0, shr
    alu r1, r2, sub
    jnz r1, writebit
    jmp next
