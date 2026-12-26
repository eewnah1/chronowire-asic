`timescale 1ns/1ps
`default_nettype none
module tb_onewire_read_rom;
    reg clk=0, rst_n=0, run=0;
    wire [7:0] pins_out, pins_oe;
    wire [7:0] pins_in;
    reg prog_we;
    reg [7:0] prog_addr;
    reg [15:0] prog_data;
    reg [15:0] image [0:255];
    reg slave_drive;
    integer low_start;
    integer write_bits;
    integer read_byte_index;
    integer read_bit_index;
    integer slave_state;
    reg [7:0] command_shift;
    reg [7:0] rom [0:7];
    always #10 clk=~clk;

    wire controller_low = pins_oe[0] && !pins_out[0];
    wire bus = (controller_low || slave_drive) ? 1'b0 : 1'b1;
    assign pins_in = {7'b1111111, bus};

    chronowire_engine dut(
        .clk(clk), .rst_n(rst_n), .run(run), .pins_in(pins_in),
        .pins_out(pins_out), .pins_oe(pins_oe),
        .prog_we(prog_we), .prog_addr(prog_addr), .prog_data(prog_data),
        .host_rx_we(1'b0), .host_rx_data(8'd0), .host_rx_full(),
        .host_tx_rd(1'b0), .host_tx_data(), .host_tx_empty(),
        .running(), .pc_out(), .event_out(), .event_in(16'd0)
    );
`include "engine_load.vh"

    function [7:0] crc8_byte;
        input [7:0] crc_in;
        input [7:0] data;
        integer i;
        reg [7:0] crc;
        begin
            crc = crc_in ^ data;
            for (i = 0; i < 8; i = i + 1) begin
                if (crc[0]) crc = (crc >> 1) ^ 8'h8c;
                else crc = crc >> 1;
            end
            crc8_byte = crc;
        end
    endfunction

    // After a long reset low pulse ends, emit a standard presence pulse:
    // wait 30 us, pull low for 120 us, then release into command-receive state.
    always @(posedge bus) begin
        if (slave_state == 0 && ($time - low_start) > 400000) begin
            #30000;
            slave_drive = 1'b1;
            slave_state = 1;
            #120000;
            slave_drive = 1'b0;
            #1000;
            slave_state = 2;
        end
    end

    // Measure master low pulses. In command state, a short pulse is a one and
    // a long pulse is a zero, LSB first. After Read ROM (0x33), answer read
    // slots from the independent ROM image below.
    always @(negedge bus) begin
        low_start = $time;
        if (slave_state == 3 && read_byte_index < 8) begin
            if (!rom[read_byte_index][read_bit_index]) begin
                slave_drive = 1'b1;
                #45000 slave_drive = 1'b0;
            end
            if (read_bit_index == 7) begin
                read_bit_index = 0;
                read_byte_index = read_byte_index + 1;
            end else begin
                read_bit_index = read_bit_index + 1;
            end
        end
    end

    always @(posedge bus) begin
        if (slave_state == 2) begin
            if (($time - low_start) < 30000)
                command_shift = command_shift | (8'h01 << write_bits);
            if (write_bits == 7) begin
                if (command_shift == 8'h33) begin
                    slave_state = 3;
                end else begin
                    slave_state = 5;
                end
                write_bits = 0;
            end else begin
                write_bits = write_bits + 1;
            end
        end
    end

    reg [7:0] expected_crc;
    initial begin
        slave_drive=0; low_start=0; write_bits=0;
        read_byte_index=0; read_bit_index=0; slave_state=0;
        command_shift=0;
        rom[0]=8'h01; rom[1]=8'h12; rom[2]=8'h34; rom[3]=8'h56;
        rom[4]=8'h78; rom[5]=8'h9a; rom[6]=8'hbc; rom[7]=8'h3d;
        expected_crc=0;
        $readmemh("onewire_read_rom.hex", image);
        repeat(4) @(posedge clk); rst_n=1;
        repeat(2) @(posedge clk); load_image(120);
        @(negedge clk);
        run=1;
        repeat(300000) @(posedge clk);

        expected_crc = crc8_byte(expected_crc, rom[0]);
        expected_crc = crc8_byte(expected_crc, rom[1]);
        expected_crc = crc8_byte(expected_crc, rom[2]);
        expected_crc = crc8_byte(expected_crc, rom[3]);
        expected_crc = crc8_byte(expected_crc, rom[4]);
        expected_crc = crc8_byte(expected_crc, rom[5]);
        expected_crc = crc8_byte(expected_crc, rom[6]);
        $display("W1ROM cmd=%02x state=%0d calc_crc=%02x wire_crc=%02x status=%02x expected=%02x event=%02x txc=%0d",
                 command_shift, slave_state, dut.tx_fifo[0], dut.tx_fifo[1], dut.tx_fifo[2], expected_crc, dut.event_out, dut.tx_count);
        if (command_shift !== 8'h33) begin $display("FAIL slave did not receive Read ROM"); $fatal; end
        if (expected_crc !== 8'h3d) begin $display("FAIL testbench CRC model"); $fatal; end
        if (dut.tx_count < 3) begin $display("FAIL missing CRC result FIFO bytes"); $fatal; end
        if (dut.tx_fifo[0] !== expected_crc) begin $display("FAIL firmware-calculated CRC mismatch"); $fatal; end
        if (dut.tx_fifo[1] !== rom[7]) begin $display("FAIL wire CRC was not reported"); $fatal; end
        if (dut.tx_fifo[2] !== 8'h01) begin $display("FAIL on-chip CRC validation status"); $fatal; end
        if (dut.event_out[1] !== 1'b1) begin $display("FAIL completion event"); $fatal; end
        $display("PASS onewire read rom crc8 validation");
        $finish;
    end
endmodule
