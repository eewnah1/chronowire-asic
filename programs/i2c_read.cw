; I2C controller random-read transaction with repeated START.
; Pin map: 4=SDA, 5=SCL. Both are open-drain: pins_out stays zero and OE
; selects whether each line is driven low. Released lines are pulled high externally.
; Host FIFO supplies three bytes: device address+W, register address, device address+R.
; The engine writes the first two bytes, generates a repeated START, writes the
; read address, receives one data byte, NACKs it, generates STOP, and reports
; the received byte plus the number of acknowledged address/command bytes.
    out 0x00
    oe 0x00
    ldi r2, 1         ; constant one
    ldi r5, 0x10      ; SDA input mask
    ldi r4, 0         ; count of completed write-phase bytes
    ldi r7, 0         ; ACK count/status
    delay 50          ; bus free time

    ; Initial START: SDA falls while SCL is high, then SCL falls.
    oe 0x10
    delay 15
    oe 0x30
    delay 15
    pop r0            ; device address+W
    jmp writebyte

; Common open-drain byte transmitter. Input byte is in r0. Bits are MSB first.
; After the eighth bit, SDA is released and SDA is sampled during the ACK clock.
writebyte:
    ldi r1, 8
    ldi r6, 0x80
writebit:
    alu r3, r0, mov
    alu r3, r6, and
    jz r3, writedata0
    oe 0x20           ; SDA released, SCL low
    jmp writedataset
writedata0:
    oe 0x30           ; SDA low, SCL low
    nop
writedataset:
    delay 7
    jz r3, writehigh0
    oe 0x00           ; SCL released, SDA released/high
    jmp writehighdone
writehigh0:
    oe 0x10           ; SCL released, SDA held low
    nop
writehighdone:
    wait 5, 1         ; honor clock stretching while SCL is released
    delay 15
    jz r3, writelow0
    oe 0x20           ; SCL low, SDA released
    jmp writelowdone
writelow0:
    oe 0x30           ; SCL low, SDA low
    nop
writelowdone:
    delay 7
    alu r6, r6, shr
    alu r1, r2, sub
    jnz r1, writebit

    ; ACK bit: release SDA, pulse SCL, sample SDA while high.
    oe 0x20
    delay 7
    oe 0x00
    wait 5, 1
    delay 7
    in r3
    alu r3, r5, and
    jnz r3, writeackdone   ; high means NACK/no acknowledge
    alu r7, r2, add
writeackdone:
    delay 7
    oe 0x20           ; SCL low, SDA released
    delay 7

; Fixed transaction scheduler: after byte one load the register byte, after
; byte two generate repeated START and load the read-address byte, after byte
; three enter the read phase.
after_write:
    alu r4, r2, add
    alu r3, r4, mov
    alu r3, r2, sub
    jz r3, load_register_byte
    alu r3, r4, mov
    ldi r1, 2
    alu r3, r1, sub
    jz r3, repeated_start
    jmp read_setup

load_register_byte:
    pop r0            ; register address
    jmp writebyte

repeated_start:
    ; Release both lines high, then pull SDA low while SCL remains high.
    oe 0x00
    wait 5, 1
    delay 7
    oe 0x10           ; repeated START
    delay 7
    oe 0x30           ; SCL low, SDA held low
    delay 7
    pop r0            ; device address+R
    jmp writebyte

read_setup:
    ldi r1, 8
    ldi r6, 0x80
    ldi r0, 0         ; receive accumulator
readbit:
    oe 0x20           ; release SDA while holding SCL low
    delay 7
    oe 0x00           ; release SCL; target may stretch it low
    wait 5, 1
    delay 7
    in r3             ; sample MSB-first data while SCL is high
    alu r3, r5, and
    jz r3, readbit0
    alu r0, r6, or
    jmp readbitdone
readbit0:
    nop
    nop
readbitdone:
    delay 7
    oe 0x20           ; SCL low, SDA released
    delay 7
    alu r6, r6, shr
    alu r1, r2, sub
    jnz r1, readbit

    ; NACK the final/only byte by leaving SDA released through the ninth clock.
    oe 0x20
    delay 7
    oe 0x00
    wait 5, 1
    delay 7
    oe 0x20
    delay 7

    ; STOP: hold SDA low, release SCL, then release SDA.
    oe 0x30
    delay 7
    oe 0x10
    wait 5, 1
    delay 7
    oe 0x00
    push r0           ; received data byte
    push r7           ; count of ACKs observed during three write-phase bytes
    event 4, 1
    halt
