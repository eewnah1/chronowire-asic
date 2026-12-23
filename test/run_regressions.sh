#!/usr/bin/env bash
# Fast RTL evidence regression: protocol firmware running on the Chronowire core.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p output

assemble() {
    python3 ../tools/asm.py "../programs/$1.cw" -o "$1.hex" --check > "output/$1.asm.log"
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

assemble blink
assemble uart_tx
assemble uart_rx
assemble spi_master
assemble i2c_write

run_iverilog engine_smoke tb_engine.v ../src/chronowire_engine.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
run_uart_tx
run_iverilog uart_rx tb_uart_rx.v ../src/chronowire_engine.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
run_iverilog spi_master tb_spi_master.v ../src/chronowire_engine.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
run_iverilog i2c_write tb_i2c_write.v ../src/chronowire_engine.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
run_iverilog top_smoke tb_top.v ../src/project.v ../src/chronowire_engine.v ../src/chronowire_host.v ../src/chronowire_capture.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
run_iverilog capture_host tb_capture_host.v ../src/project.v ../src/chronowire_engine.v ../src/chronowire_host.v ../src/chronowire_capture.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v
run_iverilog fault_host tb_fault_host.v ../src/project.v ../src/chronowire_engine.v ../src/chronowire_host.v ../src/chronowire_capture.v sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v

echo "PASS all direct RTL regressions"
