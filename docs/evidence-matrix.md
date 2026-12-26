# Chronowire claim-to-evidence matrix

This matrix is deliberately narrow: a claim appears here only when it is tied to an executable artifact, an independent protocol model/decoder, or a reproducible build flow. Unless stated otherwise, commands are run from the repository root and detailed logs are left under `test/output/`.

The complete local evidence entry point is:

```sh
test/run_regressions.sh
```

## Protocol and hardware-function claims

| Claim | Evidence | Expected evidence artifact |
|---|---|---|
| Four programmable engines execute firmware from IHP SRAM program memory | `tb_engine.v` exercises SRAM-backed execution through the engine memory interface | `PASS engine smoke` in `test/output/engine_smoke.log` |
| UART transmit firmware generates correctly spaced 8N1 frames | `tb_uart_tx.v` plus independent `tools/decode_uart_tx_log.py` edge decoder | `PASS uart tx timing`; decoded bytes `55 a5 00 ff` |
| UART receive firmware samples and reconstructs wire bytes | `tb_uart_rx.v` independent UART driver/checker | `PASS uart rx decode` |
| SPI controller evidence covers mode 0 | `tb_spi_master.v` independent mode-0 target model | `PASS spi mode0 full duplex` |
| SPI controller evidence covers modes 1, 2 and 3 | `tb_spi_mode.v` mode-aware independent target run as `+mode=1/2/3` against `spi_mode1/2/3.hex` | `PASS spi mode1 full duplex`, `PASS spi mode2 full duplex`, `PASS spi mode3 full duplex` |
| I²C open-drain controller writes bytes, observes ACKs and honors clock stretching | `tb_i2c_write.v` independent open-drain target that stretches SCL during the transaction | `PASS i2c open-drain write with clock stretching` |
| I²C controller performs a repeated-start register read, observes three ACKs, receives data, NACKs and STOPs | `tb_i2c_read.v` independent byte-oriented open-drain target with a register-read transaction model | `PASS i2c repeated-start read` |
| JTAG firmware navigates a TAP into Shift-DR and transfers data | `tb_jtag_dr.v` independent TAP state machine | `PASS jtag shift-dr navigation` |
| SWD firmware performs reset/select and reads an IDCODE | `tb_swd_idcode.v` independent SWD target model | `PASS swd idcode read` |
| PS/2 device firmware generates open-drain frames and calculates odd parity on-chip | `tb_ps2_tx.v` frame/timing checker; parity loop is in `programs/ps2_tx.cw` | `PASS ps2 open-drain transmit frame` |
| WS2812 firmware generates decodable GRB timing | `tb_ws2812.v` plus independent `tools/decode_ws2812_log.py` edge timing decoder | `WS2812 decoded GRB: 804020; errors=0` |
| 1-Wire controller generates reset/presence and write-slot timing | `tb_onewire_write.v` plus independent `tools/decode_onewire_log.py` edge decoder | `PASS onewire external decode` |
| 1-Wire Read ROM firmware calculates and validates CRC8 on-chip | `programs/onewire_read_rom.cw` performs the CRC update in engine firmware; `tb_onewire_read_rom.v` independently supplies a ROM image and recomputes the expected CRC | `PASS onewire read rom crc8 validation` with calculated CRC `3d`, wire CRC `3d`, status `01` |
| Timestamped pin-edge capture is SRAM-backed and host-readable | `tb_capture_host.v` exercises capture and CSR trace-window readout | `PASS capture host readout` |
| Capture, triggers and controlled inversion operate through the full top-level host interface | `tb_fault_host.v` programs trigger/fault CSRs through host SPI and observes controlled inversion | `PASS trigger controlled fault injection` |
| The reverse-engineering workflow closes the loop from capture to replay to mutation | `tb_capture_uart.v` writes hardware trace records; `tools/replay_uart_trace.py` reconstructs timing and emits replay firmware; `tb_uart_replay.v` and `tools/decode_uart_edges.py` validate clean and mutated replay | clean byte `5a` and mutated byte `5e` each decode with `PASS uart replay external decode` |

## Verification-methodology claims

| Claim | Evidence | Expected evidence artifact |
|---|---|---|
| Timing-critical counted loops are statically analyzed rather than merely simulated once | `tools/chronowire_asm.py --check --strict-timing` is run for UART, SPI, JTAG, PS/2 and SWD firmware in `test/run_regressions.sh` | per-program `test/output/*.asm.log` files report uniform loop costs; assembler exits nonzero for uneven/unproven leaf loops |
| RTL behavior is compared with an executable Python reference model | `python3 tools/diff_random.py --seeds 20 --cycles 180` | `PASS differential random (20 seeds x 180 cycles)` |
| The evidence suite detects meaningful RTL faults | `python3 tools/mutation_test.py` applies targeted mutations in branch logic, ALU behavior, capture level and fault injection | `PASS mutation campaign (4/4 mutants killed)` |
| Protocol claims are not self-certified only by the implementation | Independent RTL target models are used for SPI/I²C/JTAG/SWD/1-Wire, and Python edge decoders are used for UART/WS2812/1-Wire/replay evidence | the decoder/model outputs listed in the protocol table above |
| The repository reproduces from a clean checkout | GitHub Actions `test` workflow runs the direct regression suite on every push | green `test` workflow for the submitted commit |
| The design hardens through the Tiny Tapeout/IHP flow | GitHub Actions `gds` workflow runs LibreLane hardening, LVS, gate-level smoke simulation and hosted precheck | green `gds` workflow for the exact submitted commit |
| Chip/host responsibilities are explicit | `docs/architecture.md` section “Chip/host responsibility boundary”; README section “Chip/host split and reuse disclosure” | documentation in the submitted commit, plus protocol tests showing wire behavior generated/sampled by engine firmware |
| Licensing and reuse are explicit | `LICENSE`, `NOTICE`, README reuse disclosure, and source attribution in `src/pdn_cfg.tcl` | Apache-2.0 license detection and accurate attribution in the submitted commit |

## Explicit non-claims

The following are not claimed as evidence at this stage:

- full formal proof of the design;
- lossless capture of simultaneous or one-clock-spaced pin edges;
- streaming trace readout rather than the current CSR window;
- gate-level execution of the full protocol suite beyond the existing gate-level smoke test;
- CAN, DMX512, USB or Ethernet protocol support.

These limitations are intentional scope controls, not hidden known failures. They are listed so judges can distinguish implemented evidence from future hardening work.
