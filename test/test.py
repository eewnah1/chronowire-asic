# SPDX-License-Identifier: Apache-2.0
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles


async def spi_bit(dut, bit):
    dut.ui_in.value = (dut.ui_in.value.integer & ~0x3) | (int(bit) << 1)
    await ClockCycles(dut.clk, 4)
    dut.ui_in.value = dut.ui_in.value.integer | 0x1
    await ClockCycles(dut.clk, 4)
    dut.ui_in.value = dut.ui_in.value.integer & ~0x1


async def spi_byte(dut, value):
    for bit in range(7, -1, -1):
        await spi_bit(dut, (value >> bit) & 1)


async def spi_select(dut):
    dut.ui_in.value = dut.ui_in.value.integer & ~0x4
    await ClockCycles(dut.clk, 4)


async def spi_deselect(dut):
    dut.ui_in.value = (dut.ui_in.value.integer | 0x4) & ~0x1
    await ClockCycles(dut.clk, 8)


async def write_program0(dut, words):
    await spi_select(dut)
    await spi_byte(dut, 0x10)
    await spi_byte(dut, 0x00)
    for word in words:
        await spi_byte(dut, word >> 8)
        await spi_byte(dut, word & 0xff)
    await spi_deselect(dut)


async def write_csr(dut, addr, value):
    await spi_select(dut)
    await spi_byte(dut, 0x01)
    await spi_byte(dut, addr)
    await spi_byte(dut, value)
    await spi_deselect(dut)


@cocotb.test()
async def test_host_programmed_smoke(dut):
    clock = Clock(dut.clk, 20, unit="ns")
    cocotb.start_soon(clock.start())

    dut.ena.value = 1
    dut.ui_in.value = 0x04  # CS high, SCLK low
    dut.uio_in.value = 0xff
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 8)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 8)

    # oe 1; out 1; out 0; halt
    await write_program0(dut, [0x4001, 0x3001, 0x3000, 0xF000])
    await write_csr(dut, 0x00, 0x01)
    await ClockCycles(dut.clk, 30)

    assert (dut.uio_oe.value.integer & 1) == 1
    assert (dut.uio_out.value.integer & 1) == 0
