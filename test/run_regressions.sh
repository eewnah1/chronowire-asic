#!/usr/bin/env bash
# Fast RTL evidence regression: protocol firmware running on the Chronowire core.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p output

assemble() {
    python3 ../tools/chronowire_asm.py "../programs/$1.cw" -o "$1.hex" --check > "output/$1.asm.log"
}

assemble_strict() {
    python3 ../tools/chronowire_asm.py "../programs/$1.cw" -o "$1.hex" --check --strict-timing > "output/$1.asm.log"
}

run_iverilog() {
    local name="$1"; shift
    iverilog -g2012 -DFUNCTIONAL -DSIM -o "output/$name.vvp" "$@" >"output/$name.build.log" 2>&1
    timeout 30s vvp "output/$name.vvp" >"output/$name.log" 2>&1 || {
        cat "output/$name.log"
        echo "FAIL $name simulation terminated abnormally"
        exit 1
    }
    if ! grep -q '^PASS' "output/$name.log"; then
        cat "output/$name.log"
        echo "FAIL $name did not report PASS"
        exit 1
    fi
    grep '^PASS' "output/$name.log"
}

run_uart_tx() {
    run_iverilog uart_tx tb_uart_tx.v ../src/chronowire_engine.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
    python3 ../tools/decode_uart_tx_log.py output/uart_tx.log
}

assemble_strict blink
assemble_strict uart_tx
assemble_strict uart_rx
assemble_strict spi_master
assemble_strict spi_mode1
assemble_strict spi_mode2
assemble_strict spi_mode3
assemble i2c_write
assemble i2c_read
assemble_strict jtag_dr
assemble_strict ps2_tx
assemble_strict swd_idcode
assemble ws2812
assemble onewire_write
assemble onewire_read_rom

run_iverilog engine_smoke tb_engine.v ../src/chronowire_engine.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
run_uart_tx
run_iverilog uart_rx tb_uart_rx.v ../src/chronowire_engine.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
run_iverilog spi_master tb_spi_master.v ../src/chronowire_engine.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
iverilog -g2012 -DFUNCTIONAL -DSIM -o output/spi_modes.vvp tb_spi_mode.v ../src/chronowire_engine.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v >output/spi_modes.build.log 2>&1
for spi_mode in 1 2 3; do
    timeout 30s vvp output/spi_modes.vvp "+mode=$spi_mode" "+hex=spi_mode$spi_mode.hex" >"output/spi_mode$spi_mode.log" 2>&1 || {
        cat "output/spi_mode$spi_mode.log"
        echo "FAIL spi_mode$spi_mode simulation terminated abnormally"
        exit 1
    }
    if ! grep -q '^PASS' "output/spi_mode$spi_mode.log"; then
        cat "output/spi_mode$spi_mode.log"
        echo "FAIL spi_mode$spi_mode did not report PASS"
        exit 1
    fi
    grep '^PASS' "output/spi_mode$spi_mode.log"
done
run_iverilog i2c_write tb_i2c_write.v ../src/chronowire_engine.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
run_iverilog i2c_read tb_i2c_read.v ../src/chronowire_engine.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
run_iverilog jtag_dr tb_jtag_dr.v ../src/chronowire_engine.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
run_iverilog ps2_tx tb_ps2_tx.v ../src/chronowire_engine.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
run_iverilog swd_idcode tb_swd_idcode.v ../src/chronowire_engine.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
run_iverilog ws2812 tb_ws2812.v ../src/chronowire_engine.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
python3 ../tools/decode_ws2812_log.py output/ws2812.log
run_iverilog onewire_write tb_onewire_write.v ../src/chronowire_engine.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
python3 ../tools/decode_onewire_log.py output/onewire_write.log
run_iverilog onewire_read_rom tb_onewire_read_rom.v ../src/chronowire_engine.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
run_iverilog top_smoke tb_top.v ../src/project.v ../src/chronowire_engine.v ../src/chronowire_host.v ../src/chronowire_capture.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
run_iverilog capture_host tb_capture_host.v ../src/project.v ../src/chronowire_engine.v ../src/chronowire_host.v ../src/chronowire_capture.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
run_iverilog capture_uart tb_capture_uart.v ../src/project.v ../src/chronowire_engine.v ../src/chronowire_host.v ../src/chronowire_capture.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
python3 ../tools/replay_uart_trace.py output/capture_uart_trace.hex --out-dir output
source output/uart_replay_meta.env
cp output/uart_replay_clean.hex output/uart_replay.hex
run_iverilog uart_replay tb_uart_replay.v ../src/chronowire_engine.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
python3 ../tools/decode_uart_edges.py output/uart_replay.log --bit "$PERIOD" --expect "$CLEAN_BYTE"
cp output/uart_replay_mutated.hex output/uart_replay.hex
run_iverilog uart_replay tb_uart_replay.v ../src/chronowire_engine.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
python3 ../tools/decode_uart_edges.py output/uart_replay.log --bit "$PERIOD" --expect "$MUTATED_BYTE"
run_iverilog fault_host tb_fault_host.v ../src/project.v ../src/chronowire_engine.v ../src/chronowire_host.v ../src/chronowire_capture.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v

python3 ../tools/diff_random.py --seeds 20 --cycles 180
python3 ../tools/mutation_test.py

echo "PASS all direct RTL regressions"
