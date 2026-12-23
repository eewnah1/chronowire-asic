# Chronowire

Chronowire is a cycle-precise programmable protocol-emulation ASIC for the Jane Street Protocol Emulator ASIC Competition, targeting Tiny Tapeout `ttihp27a` on IHP SG13CMOS5L in an 8x4 tile allocation.

The design goal is not to hard-wire UART, SPI or I²C. Those protocols are firmware for four small deterministic pin-timing engines. The differentiating hardware is aimed at hardware debugging and reverse engineering: timestamped pin-edge capture, programmable triggers and controlled wire-fault injection run alongside the programmable engines.

## Architecture at a glance

- Four independent 16-bit instruction engines, each with a 256-word IHP SRAM program store and zero-throughput-loss fetch-ahead execution.
- Eight bidirectional protocol pins with per-pin engine ownership and push-pull/open-drain style control.
- Oversampled SPI host interface for program loading, control, data FIFOs and status.
- Byte FIFOs in both host directions for streaming protocol payloads.
- Shared event flags for inter-engine coordination.
- 256-entry timestamped edge-capture ring buffer backed by two IHP SRAM macros, with host CSR readout.
- One-shot trigger-conditioned fault injection that can invert selected pin transitions without changing firmware.
- Python assembler and executable reference model in `tools/`.

The architecture manual in `docs/architecture.md` identifies which pieces are implemented, which are provisional, and which are planned hardening work.

## Quick start

Run the complete direct RTL evidence suite (requires Icarus Verilog and Python 3):

```sh
test/run_regressions.sh
```

Current evidence includes SRAM-backed engine execution, UART TX/RX timing and decode, SPI mode-0 full duplex against an independent target model, open-drain I²C writes with ACK status, host trace readout, and trigger-controlled fault injection. The Tiny Tapeout cocotb smoke test runs with:

```sh
cd test
make clean
make
python -m cocotb_tools.check_results results.xml
```

## License

Apache-2.0. See `LICENSE`.
