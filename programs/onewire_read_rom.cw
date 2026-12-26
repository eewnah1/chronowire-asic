; 1-Wire Read ROM demonstration with on-chip CRC8 validation.
; Pin map: 0=1-Wire open-drain data. The controller resets the bus, observes
; presence, writes command 0x33 (Read ROM), reads eight bytes LSB first,
; updates the Maxim/Dallas CRC8 over the first seven bytes in engine firmware,
; and compares it with the eighth byte read from the wire.
; Timing uses the 20 ns core clock. Read/write slots exceed 60 us.
    out 0x00
    oe 0x00          ; released high through the external pull-up
    ldi r2, 1        ; constant one/LSB mask
    ldi r7, 0x8c     ; reflected CRC8 polynomial for right-shift update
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

    ; Write Read ROM command 0x33, LSB first.
    ldi r0, 0x33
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
    oe 0x01          ; write zero: low for most of the time slot
    delay 2999
    oe 0x00
    delay 99
    nop              ; approximately balance write-one/write-zero control paths
writedone:
    delay 99         ; inter-slot recovery
    alu r0, r0, shr
    alu r1, r2, sub
    jnz r1, writebit

    ; Read eight ROM bytes. r4 counts remaining bytes, r0 is the moving
    ; bit mask, r5 accumulates each byte, and r6 is the on-chip CRC8 state.
    ldi r6, 0
    ldi r4, 8
readbyte:
    ldi r1, 8
    ldi r0, 1
    ldi r5, 0
readbit:
    oe 0x01          ; start read slot with a short master low pulse
    delay 299
    oe 0x00
    delay 249        ; sample about 11 us after the falling edge
    in r3
    alu r3, r2, and
    jz r3, read0
    alu r5, r0, or
    jmp readsampled
read0:
    nop
    nop
readsampled:
    delay 2499       ; complete the slot and provide recovery time
    alu r0, r0, shl
    alu r1, r2, sub
    jnz r1, readbit

    ; The first seven bytes enter the CRC. The eighth byte is the wire CRC.
    alu r3, r4, mov
    alu r3, r2, sub
    jz r3, finalbyte

    ; crc ^= byte, then eight right-shift/conditional-xor steps. The update
    ; occurs in the ASIC firmware; the host does not calculate or patch it.
    alu r6, r5, xor
    ldi r1, 8
crcbit:
    alu r3, r6, mov
    alu r3, r2, and
    jz r3, crceven
    alu r6, r6, shr
    alu r6, r7, xor
    jmp crcstepdone
crceven:
    alu r6, r6, shr
    nop
crcstepdone:
    alu r1, r2, sub
    jnz r1, crcbit
    alu r4, r2, sub
    jmp readbyte

finalbyte:
    ; Compare the wire-supplied CRC in r5 with the firmware-calculated CRC
    ; in r6. Report calculated CRC, wire CRC, then status (1 valid, 0 invalid).
    alu r3, r5, mov
    alu r3, r6, xor
    push r6
    push r5
    jz r7, crc_equal ; r7 branch form tests the zero flag left by XOR
    ldi r3, 0
    jmp statusout
crc_equal:
    ldi r3, 1
statusout:
    push r3
    event 2, 1       ; record completion independently of the FIFO result
    halt
