; I2C controller write transaction: register-address byte plus one data byte.
; Pin map: 4=SDA, 5=SCL. Both are open-drain: pins_out stays zero and OE
; selects whether each line is driven low. Released lines are pulled high externally.
    out 0x00
    oe 0x00
    ldi r2, 1         ; constant one
    ldi r5, 0x10      ; SDA input mask
next:
    ldi r4, 2         ; two bytes: register address then data
    ldi r7, 0         ; ACK count/status
    delay 50          ; bus free time
    ; START: SDA falls while SCL is high, then SCL falls.
    oe 0x10
    delay 15
    oe 0x30
    delay 15
byteloop:
    pop r0
    ldi r1, 8
    ldi r6, 0x80
bitloop:
    alu r3, r0, mov
    alu r3, r6, and
    jz r3, data0
    oe 0x20           ; SDA released, SCL low
    jmp dataset
data0:
    oe 0x30           ; SDA low, SCL low
    nop
dataset:
    delay 7
    jz r3, high0
    oe 0x00           ; SCL released, SDA released/high
    jmp highdone
high0:
    oe 0x10           ; SCL released, SDA held low
    nop
highdone:
    wait 5, 1         ; honor clock stretching while SCL is released
    delay 15
    jz r3, low0
    oe 0x20           ; SCL low, SDA released
    jmp lowdone
low0:
    oe 0x30           ; SCL low, SDA low
    nop
lowdone:
    delay 7
    alu r6, r6, shr
    alu r1, r2, sub
    jnz r1, bitloop
    ; ACK bit: release SDA, pulse SCL, and sample SDA while high.
    oe 0x20
    delay 7
    oe 0x00
    wait 5, 1
    delay 7
    in r3
    alu r3, r5, and
    jnz r3, ackdone   ; high means NACK/no acknowledge
    alu r7, r2, add
ackdone:
    delay 7
    oe 0x20           ; SCL low, SDA released
    delay 7
    alu r4, r2, sub
    jnz r4, byteloop
    ; STOP: hold SDA low, release SCL, then release SDA.
    oe 0x30
    delay 7
    oe 0x10
    wait 5, 1
    delay 7
    oe 0x00
    push r7
    delay 50
    jmp next
