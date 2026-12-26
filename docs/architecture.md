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

Each engine executes one 16-bit instruction per core clock unless the instruction explicitly waits, delays or stalls on a FIFO. Program storage is a 256x16 IHP SRAM macro per engine. Because macro reads are synchronous, the engine fetch-ahead interface presents the next program counter while the current instruction executes; immediate-only control transfers preserve one-instruction-per-clock execution after a fixed startup latency. Branch and memory behavior are intentionally simple so static timing analysis can account for every cycle.

Firmware loading and execution are mutually exclusive on the single-port macro: host program writes are accepted only while that engine's run bit is low.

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

The assembler's `--strict-timing` mode enumerates leaf backward conditional loops and proves that every data-dependent path through each loop has the same cycle cost. It currently proves the timing-critical UART/SPI/JTAG/PS2/SWD bit loops. Variable-latency protocols such as I²C clock stretching are checked by protocol simulation instead; a loop containing `wait` or a FIFO operation is not silently claimed to be statically constant-time.

## Chip/host responsibility boundary

The chip performs the real-time protocol work: wire signaling, bit timing, sampling, open-drain control, handshakes and frame sequencing all execute as engine firmware on the ASIC. In the current evidence set this includes UART frame generation/reception, SPI clocking and duplex shifting across modes 0–3, I²C START/STOP/bit/ACK behavior with clock stretching and repeated-start reads, JTAG and SWD state/wire sequencing, PS/2 frame generation with firmware-calculated odd parity, SWD data-parity validation, and 1-Wire Read ROM CRC8 validation. The host is intentionally limited to loading programs, configuring triggers/capture, supplying or consuming payload bytes through FIFOs, and offline compilation, capture analysis, test generation and replay mutation. Those host tools do not implement wire timing.

This boundary is a design requirement rather than an implementation accident: protocol behavior must remain deterministic when the host is disconnected after firmware and data are loaded, except for protocols whose firmware deliberately waits for streaming payload data.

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

Trace-window registers:

| CSR | Meaning |
|---|---|
| `0x08` | trigger pin mask |
| `0x09` | trigger edge polarity, 1 for rising |
| `0x0a` | fault pin mask |
| `0x0b` | fault length in core clocks |
| `0x0c` | trace record index |
| `0x0d` | trace byte lane, 0 least significant through 3 most significant |
| `0x0e` | trace data byte at the selected record/lane |
| `0x0f` | capture count modulo 256 |
| `0x10` | FIFO full/empty flags |
| `0x11` | trace circular write pointer |

## Capture, trigger and fault hardware

The capture block synchronously observes all eight protocol pins. One edge per core clock is encoded as a 32-bit record containing a 28-bit cycle timestamp, the pin number and the new pin level. The timestamp wraps after approximately 5.37 seconds at 50 MHz. Records are stored as paired 16-bit halfwords in a 128-entry circular buffer physically backed by one IHP 256x16 SRAM macro. Each captured edge uses two SRAM write cycles. Hosts read records through the trace-window CSRs after disabling capture.

Trigger registers select pins and edge polarity. A trigger is one-shot per capture-enabled session; disabling capture rearms it. When a trigger fires, a programmable fault mask can XOR selected outgoing pin values for a programmable number of core clocks.

The first implementation arbitrates simultaneous same-cycle edges to the lowest-numbered pin, and an edge exactly one clock after another can be missed while the prior record writes its second halfword. Remaining hardening work includes multi-edge packing or lossless queuing, richer trigger states, streaming trace readout, and additional fault types beyond inversion.

## Known implementation state

Implemented in the current snapshot:

- four-engine structural instantiation;
- v0.1 engine execution, branch, pin, FIFO and event behavior;
- host program loading, CSR access and FIFO command paths;
- pin ownership multiplexing;
- SRAM-backed timestamped capture, host trace-window readout and one-shot trigger/fault logic;
- assembler with static leaf-loop timing proofs, executable Python reference model, randomized RTL/model differential regression, and targeted mutation testing;
- direct engine and host-programmed smoke simulations;
- RTL evidence for UART TX/RX, SPI modes 0–3 full duplex, I²C open-drain write with clock stretching, I²C repeated-start read, JTAG Shift-DR navigation, PS/2 device transmit framing, SWD IDCODE read, WS2812 GRB stream generation, 1-Wire reset/presence/write-slot control, 1-Wire Read ROM CRC8 validation, host trace readout, controlled fault injection, and capture-derived UART replay with a deliberately mutated replay variant.

Known limitations:

- trace readout is register-window based rather than a streamed burst interface;
- simultaneous same-cycle pin edges are arbitrated, and minimum-one-clock-spaced edges are not yet losslessly queued;
- UART/SPI/I²C/JTAG/SWD/PS2/1-Wire evidence uses independent RTL or Python protocol models; broader external decoder conformance and gate-level protocol regressions are still hardening work;
- no formal proof evidence is claimed yet;
- DMX512, CAN and the remaining showcase protocols are not yet implemented.

`docs/evidence-matrix.md` maps claims to evidence artifacts. These limitations are explicit so that later claims can be tied to reproducible evidence rather than inferred from the architecture narrative.
