; JTAG controller demonstration: reset the TAP, enter Shift-DR, shift one
; host-supplied byte MSB first, capture TDO, and return to Run-Test/Idle.
; Pin map: 0=TDI output, 1=TDO input, 2=TCK output, 3=TMS output.
    oe 0x0d
    out 0x08         ; TMS high, TCK low
    ldi r2, 1        ; constant one
    ldi r5, 2        ; TDO mask

    ldi r1, 5        ; five TMS-high clocks select Test-Logic-Reset
resetloop:
    out 0x08
    delay 3
    out 0x0c
    delay 3
    out 0x08
    delay 3
    alu r1, r2, sub
    jnz r1, resetloop

    out 0x00         ; TMS 0: TLR -> Run-Test/Idle
    delay 3
    out 0x04
    delay 3
    out 0x00
    delay 3

    out 0x08         ; TMS 1: -> Select-DR-Scan
    delay 3
    out 0x0c
    delay 3
    out 0x08
    delay 3

    out 0x00         ; TMS 0: -> Capture-DR
    delay 3
    out 0x04
    delay 3
    out 0x00
    delay 3

    out 0x00         ; TMS 0: -> Shift-DR
    delay 3
    out 0x04
    delay 3
    out 0x00
    delay 3

next:
    pop r0           ; byte to shift into the data register
    ldi r1, 7        ; first seven bits use TMS=0
    ldi r6, 0x80
    ldi r7, 0        ; TDO capture accumulator

bitloop:
    alu r3, r0, mov
    alu r3, r6, and
    jz r3, tdi0
    out 0x01         ; TMS 0, TCK low, TDI high
    jmp tdidone
tdi0:
    out 0x00         ; TMS 0, TCK low, TDI low
    nop
tdidone:
    delay 3
    jz r3, tckhigh0
    out 0x05         ; TMS 0, TCK high, TDI high
    jmp tckhighdone
tckhigh0:
    out 0x04         ; TMS 0, TCK high, TDI low
    nop
tckhighdone:
    delay 3
    in r3            ; sample TDO while TCK is high
    alu r3, r5, and
    jz r3, rx0
    alu r7, r6, or
    jmp rxdone
rx0:
    nop
    nop
rxdone:
    delay 2
    alu r3, r0, mov
    alu r3, r6, and
    jz r3, tcklow0
    out 0x01         ; return TCK low, TDI high
    jmp tcklowdone
tcklow0:
    out 0x00         ; return TCK low, TDI low
    nop
tcklowdone:
    delay 3
    alu r6, r6, shr
    alu r1, r2, sub
    jnz r1, bitloop

    ; Eighth bit. TMS is high on this rising edge, so the TAP leaves
    ; Shift-DR through Exit1-DR exactly after the final data bit.
    alu r3, r0, mov
    alu r3, r6, and
    alu r4, r3, mov  ; preserve the final TDI data-bit selection
    jz r3, lasttdi0
    out 0x09         ; TMS 1, TCK low, TDI high
    jmp lasttdidone
lasttdi0:
    out 0x08         ; TMS 1, TCK low, TDI low
    nop
lasttdidone:
    delay 3
    in r3            ; final TDO bit is already stable before the rising edge
    alu r3, r5, and
    jz r3, lastrx0
    alu r7, r6, or
    jmp lastrxdone
lastrx0:
    nop
    nop
lastrxdone:
    jz r4, lasthigh0
    out 0x0d         ; TMS 1, TCK high, TDI high
    jmp lasthighdone
lasthigh0:
    out 0x0c         ; TMS 1, TCK high, TDI low
    nop
lasthighdone:
    delay 3
    jz r4, lastlow0
    out 0x09         ; TCK low, TMS remains high
    jmp lastlowdone
lastlow0:
    out 0x08
    nop
lastlowdone:
    delay 3

    out 0x08         ; TMS 1: Exit1-DR -> Update-DR
    delay 3
    out 0x0c
    delay 3
    out 0x08
    delay 3

    out 0x00         ; TMS 0: Update-DR -> Run-Test/Idle
    delay 3
    out 0x04
    delay 3
    out 0x00
    delay 3

    push r7
    jmp next
