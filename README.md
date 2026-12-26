# Chronowire

Chronowire is a cycle-precise programmable protocol-emulation ASIC for the Jane Street Protocol Emulator ASIC Competition, targeting Tiny Tapeout `ttihp27a` on IHP SG13CMOS5L in an 8x4 tile allocation.

The design goal is not to hard-wire UART, SPI or I²C. Those protocols are firmware for four small deterministic pin-timing engines. The differentiating hardware is aimed at hardware debugging and reverse engineering: timestamped pin-edge capture, programmable triggers and controlled wire-fault injection run alongside the programmable engines.

## Architecture at a glance

- Four independent 16-bit instruction engines, each with a 256-word IHP SRAM program store and zero-throughput-loss fetch-ahead execution.
- Eight bidirectional protocol pins with per-pin engine ownership and push-pull/open-drain style control.
- Oversampled SPI host interface for program loading, control, data FIFOs and status.
- Byte FIFOs in both host directions for streaming protocol payloads.
- Shared event flags for inter-engine coordination.
- 128-entry timestamped edge-capture ring buffer backed by one IHP SRAM macro, with host CSR readout.
- One-shot trigger-conditioned fault injection that can invert selected pin transitions without changing firmware.
- Python assembler with static counted-loop timing proofs, randomized differential reference-model regression, targeted RTL mutation testing, and trace-to-replay firmware generation in `tools/`.

The architecture manual in `docs/architecture.md` identifies which pieces are implemented, which are provisional, and which are planned hardening work. `docs/evidence-matrix.md` maps each major claim to its reproducible evidence and explicitly lists non-claims.

## Chip/host split and reuse disclosure

Wire signaling, timing, sampling, handshakes and demonstrated frame/parity behavior execute in firmware on the ASIC. Host software is limited to program assembly/loading, payload streaming, capture analysis, test generation and offline replay mutation; it does not bit-bang or time the protocol wires. The exact responsibility boundary is documented in `docs/architecture.md`.

Chronowire's engines, protocol firmware, verification models, assembler and documentation are original to this repository. Reused infrastructure consists of the Tiny Tapeout project template/flow and IHP SRAM hardening infrastructure, plus a small Apache-2.0 SRAM power-grid bridging approach in `src/pdn_cfg.tcl` adapted with attribution from `2AMLogic/sg13cmos5l-protocol-emulator`. The repository as a whole is Apache-2.0.

## Quick start

Run the complete direct RTL evidence suite (requires Icarus Verilog and Python 3):

```sh
test/run_regressions.sh
```

Current evidence includes SRAM-backed engine execution, UART TX/RX timing and decode, SPI modes 0–3 full duplex against independent mode-aware target models, open-drain I²C writes with ACK status and exercised clock stretching, I²C repeated-start register reads with final NACK/STOP, JTAG Shift-DR navigation, PS/2 open-drain transmit framing with firmware-calculated odd parity, SWD IDCODE reads with firmware parity validation, WS2812 GRB stream timing, 1-Wire reset/presence/write-slot control, 1-Wire Read ROM with firmware-calculated CRC8 validation, host trace readout, trigger-controlled fault injection, and an end-to-end UART capture-to-replay demonstration. In the replay demonstration, hardware trace records are decoded by an independent Python script, regenerated as Chronowire firmware, and externally decoded again in both clean and deliberately mutated forms. The reference model is checked against randomized RTL execution across independent seeds. The Tiny Tapeout cocotb smoke test runs with:

```sh
cd test
make clean
make
python -m cocotb_tools.check_results results.xml
```

## License

Apache-2.0. See `LICENSE` and the ownership/attribution notice in `NOTICE`.
