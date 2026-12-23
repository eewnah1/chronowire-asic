# Chronowire

Chronowire is a cycle-precise programmable protocol-emulation ASIC for the Jane Street Protocol Emulator ASIC Competition, targeting Tiny Tapeout `ttihp27a` on IHP SG13CMOS5L in an 8x4 tile allocation.

The design goal is not to hard-wire UART, SPI or I²C. Those protocols are firmware for four small deterministic pin-timing engines. The differentiating hardware is aimed at hardware debugging and reverse engineering: timestamped pin-edge capture, programmable triggers and controlled wire-fault injection run alongside the programmable engines.

## Architecture at a glance

- Four independent 16-bit instruction engines, each with a 256-word program store.
- Eight bidirectional protocol pins with per-pin engine ownership and push-pull/open-drain style control.
- Oversampled SPI host interface for program loading, control, data FIFOs and status.
- Byte FIFOs in both host directions for streaming protocol payloads.
- Shared event flags for inter-engine coordination.
- Free-running timestamp counter and edge-capture ring buffer.
- Trigger-conditioned fault injection that can perturb selected pin transitions without changing firmware.
- Python assembler and executable reference model in `tools/`.

This is an early implementation snapshot. The architecture manual in `docs/architecture.md` identifies which pieces are implemented, which are provisional, and which are planned hardening work.

## Quick start

```sh
python3 tools/asm.py programs/blink.cw --check -o test/blink.hex
cd test
iverilog -g2012 -o tb_engine.vvp tb_engine.v ../src/chronowire_engine.v
vvp tb_engine.vvp
```

Top-level smoke test:

```sh
cd test
iverilog -g2012 -o /tmp/chronowire-top.vvp ../src/*.v tb_top.v
vvp /tmp/chronowire-top.vvp
```

## License

Apache-2.0. See `LICENSE`.
