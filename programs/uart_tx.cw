; UART 8N1 transmit skeleton at a test bit period of 32 core cycles.
; Data bytes arrive in the host-to-engine FIFO. Pin 0 is TX, idle high.
    oe 0x01
    out 0x01
next:
    pop r0
    ldi r1, 8
    out 0x00          ; start bit
    delay 27          ; start bit total budget, conservatively aligned by checker
bitloop:
    alu r0, r0, shr
    jz r7, send_zero  ; placeholder static branch; refined in ISA v0.2
send_one:
    out 0x01
    jmp bitdone
send_zero:
    out 0x00
bitdone:
    delay 27
    ldi r2, 1
    alu r1, r2, sub
    jnz r1, bitloop
    out 0x01          ; stop bit / idle
    delay 27
    jmp next
