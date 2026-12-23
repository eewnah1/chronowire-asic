; Smoke-test program: toggle pin 0 eight times, then halt.
    oe 0x01
    ldi r1, 8
loop:
    out 0x01
    delay 7
    out 0x00
    delay 7
    ldi r2, 1
    alu r1, r2, sub
    jnz r1, loop
    halt
