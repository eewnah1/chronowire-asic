; PS/2 device-mode transmit demonstration. Sends one host-supplied byte as an
; 11-bit keyboard frame: start 0, eight data bits LSB first, odd parity, stop 1.
; Pin map: 0=DATA open-drain, 1=CLOCK open-drain. pins_out remains zero;
; oe selects whether each wire is driven low or released to its pull-up.
    out 0x00
    oe 0x00
next:
    pop r0
    alu r1, r0, mov  ; copy for parity calculation
    ldi r2, 1        ; one/LSB mask
    ldi r3, 8
    ldi r6, 0        ; even-parity accumulator
parityloop:
    alu r4, r1, mov
    alu r4, r2, and
    alu r6, r4, xor
    alu r1, r1, shr
    alu r3, r2, sub
    jnz r3, parityloop
    ; Convert even parity in r6 to the odd-parity bit: invert bit zero.
    alu r6, r2, xor

    ; Start bit 0.
    oe 0x01          ; DATA low, CLOCK released
    delay 4
    oe 0x03          ; DATA low, CLOCK low
    delay 8
    oe 0x01          ; CLOCK released
    delay 8

    ldi r3, 8        ; eight data bits, LSB first
dataloop:
    alu r4, r0, mov
    alu r4, r2, and
    jz r4, data0
    oe 0x00          ; data bit 1: DATA released, CLOCK released
    delay 4
    oe 0x02          ; CLOCK low, DATA released
    delay 8
    oe 0x00          ; CLOCK released
    delay 8
    jmp datadone
data0:
    oe 0x01          ; DATA low, CLOCK released
    delay 4
    oe 0x03          ; DATA low, CLOCK low
    delay 8
    oe 0x01          ; CLOCK released, DATA held low
    delay 8
    nop               ; balance the jmp on the data-one path
datadone:
    alu r0, r0, shr
    alu r3, r2, sub
    jnz r3, dataloop

    ; Odd-parity bit.
    jz r6, parity0
    oe 0x00          ; parity 1: DATA released
    delay 4
    oe 0x02
    delay 8
    oe 0x00
    delay 8
    jmp paritydone
parity0:
    oe 0x01          ; parity 0: DATA low
    delay 4
    oe 0x03
    delay 8
    oe 0x01
    delay 8
paritydone:

    ; Stop bit 1, then leave both open-drain wires released.
    oe 0x00
    delay 4
    oe 0x02
    delay 8
    oe 0x00
    delay 12
    jmp next
