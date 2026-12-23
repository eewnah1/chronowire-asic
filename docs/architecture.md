# Chronowire architecture

## Intent

Chronowire treats protocol emulation as a timing problem rather than as a collection of fixed-function peripherals. UART, SPI, I²C, JTAG, SWD and related protocols are programs executed by small deterministic engines. The hardware around those engines is intended for the use case that motivated the competition: hardware debugging and reverse engineering.

The distinguishing combination is:

1. deterministic protocol execution;
2. concurrent timestamped capture of pin edges;
3. programmable trigger conditions;
4. controlled wire-fault injection without changing the protocol program;
5. several independent engines that can emulate, observe, bridge or perturb different parts of a transaction.

## Pin budget

Tiny Tapeout provides 8 dedicated inputs, 8 dedicated outputs and 8 bidirectional pins.

| Pins | Use |
|---|---|
| `ui[0]` | host SPI SCLK |
| `ui[1]` | host SPI MOSI |
| `ui[2]` | host SPI CS_N |
| `ui[3]` | auxiliary trigger input (reserved) |
| `ui[7:4]` | reserved |
| `uo[0]` | host SPI MISO |
| `uo[1]` | interrupt / trigger status |
| `uo[2]` | fault injector active |
| `uo[3]` | trigger fired |
| `uo[4]` | capture overflow |
| `uo[7:5]` | low capture-count bits for board-level visibility |
| `uio[7:0]` | protocol pins 0–7 |

## Engines

Each engine executes one 16-bit instruction per core clock unless the instruction explicitly waits, delays or stalls on a FIFO. Branch and memory behavior are intentionally simple so static timing analysis can account for every cycle.

Current ISA v0.1:

| Opcode | Mnemonic | Meaning |
|---|---|---|
| `0` | `delay n` | occupy `n+1` total cycles |
| `1` | `ldi rd, imm` | load 8-bit immediate |
| `2` | `alu rd, rs, fn` | mov/add/sub/and/or/xor/shl/shr/not |
| `3` | `out imm` | drive output shadow from immediate |
| `4` | `oe imm` | drive output-enable shadow from immediate |
| `5` | `outr rs` | drive output shadow from register |
| `6` | `oer rs` | drive output-enable shadow from register |
| `7` | `wait pin, level` | stall until selected pin level matches |
| `8` | `jmp addr` | absolute jump |
| `9` | `jz rd, addr` | jump if register zero (`r7` means zero flag) |
| `a` | `jnz rd, addr` | jump if register nonzero (`r7` means not zero flag) |
| `b` | `push rs` | push byte to engine-to-host FIFO, stall if full |
| `c` | `pop rd` | pop byte from host-to-engine FIFO, stall if empty |
| `d` | `in rd` | sample all eight protocol pins |
| `e` | `event mask, set` | set or clear shared event flags |
| `f` | `halt` | stop until run is dropped and raised |

This ISA is a deliberately small foundation, not the final feature ceiling. The verifier treats variable-latency operations (`wait`, FIFO operations) separately from statically bounded straight-line instruction timing.

## Host interface

The host port is an oversampled SPI mode-0 target. It is intended to be driven by the RP2350 on the Tiny Tapeout demo board at a rate slow enough for reliable oversampling.

Commands are currently:

| Command | Format | Meaning |
|---|---|---|
| `0x01` | `01 aa dd` | write control/status register |
| `0x02` | `02 aa xx...` | read control/status register stream |
| `0x10+e` | `1x aa hi lo ...` | write engine `e` program memory, auto-incrementing |
| `0x20+e` | `2x 00 dd ...` | write host-to-engine FIFO |
| `0x30+e` | `3x 00 xx ...` | read engine-to-host FIFO stream |

Control register `0x00` bits 3:0 enable the four engines, bit 4 enables capture, and bit 5 enables fault injection. Pin ownership registers select which engine may drive each protocol pin.

## Capture, trigger and fault hardware

The capture block synchronously observes all eight protocol pins. Edges are timestamped against a free-running 32-bit core-clock counter and stored in a circular trace buffer. Trigger registers select pins and edge polarity. When a trigger fires, a programmable fault mask can XOR selected outgoing pin values for a programmable number of core clocks.

The present RTL implements the first version of this mechanism. Remaining hardening work includes host-efficient trace readout, multi-edge packing, richer trigger states, and physically efficient SRAM backing.

## Known implementation state

Implemented in the current snapshot:

- four-engine structural instantiation;
- v0.1 engine execution, branch, pin, FIFO and event behavior;
- host program loading, CSR access and FIFO command paths;
- pin ownership multiplexing;
- first-pass timestamped capture and trigger/fault logic;
- assembler and initial Python reference model;
- direct engine and host-programmed smoke simulations.

Known limitations:

- program storage is currently behavioral RTL memory; the physical design must migrate to IHP SRAM macros before final hardening;
- trace readout is not yet host-efficient;
- UART/SPI/I²C firmware is at skeleton stage and not yet a conformance claim;
- no gate-level, formal, mutation or external-decoder evidence is claimed yet.

These limitations are explicit so that later claims can be tied to reproducible evidence rather than inferred from the architecture narrative.
