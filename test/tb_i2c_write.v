`timescale 1ns/1ps
`default_nettype none
module tb_i2c_write;
    reg clk=0, rst_n=0, run=0;
    reg [7:0] pins_in;
    wire [7:0] pins_out, pins_oe;
    reg slave_drive;
    reg slave_scl_low;
    reg stretch_once;
    reg [7:0] shift;
    reg [7:0] bytes [0:1];
    integer bit_count;
    integer byte_count;
    integer ack_count;
    wire controller_sda_low = pins_oe[4] && (pins_out[4] == 1'b0);
    wire controller_scl_low = pins_oe[5] && (pins_out[5] == 1'b0);
    wire sda_line = (controller_sda_low || slave_drive) ? 1'b0 : 1'b1;
    wire scl_line = (controller_scl_low || slave_scl_low) ? 1'b0 : 1'b1;
    reg prog_we;
    reg [7:0] prog_addr;
    reg [15:0] prog_data;
    reg [15:0] image [0:255];
    always #10 clk=~clk;

    chronowire_engine dut(
        .clk(clk), .rst_n(rst_n), .run(run), .pins_in(pins_in),
        .pins_out(pins_out), .pins_oe(pins_oe),
        .prog_we(prog_we), .prog_addr(prog_addr), .prog_data(prog_data),
        .host_rx_we(1'b0), .host_rx_data(8'd0), .host_rx_full(),
        .host_tx_rd(1'b0), .host_tx_data(), .host_tx_empty(),
        .running(), .pc_out(), .event_out(), .event_in(16'd0)
    );
`include "engine_load.vh"


    always @* begin
        pins_in = 8'hff;
        pins_in[4] = sda_line;
        pins_in[5] = scl_line;
    end

    // Independent byte-oriented I2C target. It does not decode an address
    // because the programmed transaction is register-address + data; it
    // captures both bytes and acknowledges each byte.
    always @(negedge sda_line) begin
        if (scl_line) bit_count = 0;
    end

    always @(posedge scl_line) begin
        if (bit_count < 8) begin
            shift = {shift[6:0], sda_line};
            if (bit_count == 7) begin
                if (byte_count < 2) bytes[byte_count] = shift;
                byte_count = byte_count + 1;
            end
            bit_count = bit_count + 1;
        end else if (bit_count == 8) begin
            bit_count = 9;
        end
    end

    always @(negedge scl_line) begin
        if (!stretch_once && byte_count == 0 && bit_count == 1) begin
            stretch_once = 1'b1;
            slave_scl_low = 1'b1;
            #20000 slave_scl_low = 1'b0;
        end
        if (bit_count == 8) begin
            slave_drive = 1'b1;
            ack_count = ack_count + 1;
        end else if (bit_count == 9) begin
            slave_drive = 1'b0;
            bit_count = 0;
        end
    end

    initial begin
        slave_drive=0; slave_scl_low=0; stretch_once=0; shift=0; bit_count=0; byte_count=0; ack_count=0;
        bytes[0]=0; bytes[1]=0;
        $readmemh("i2c_write.hex", image);
        repeat(4) @(posedge clk); rst_n=1;
        repeat(2) @(posedge clk); load_image(80);
        @(negedge clk);
        dut.rx_fifo[0] = 8'h52;   // register address/command byte
        dut.rx_fifo[1] = 8'ha6;   // payload byte
        dut.rx_count = 2;
        run=1;
        repeat(3500) @(posedge clk);
        $display("I2C bytes=%02x %02x byte_count=%0d ack_count=%0d status=%02x tx_count=%0d",
                 bytes[0], bytes[1], byte_count, ack_count, dut.tx_fifo[0], dut.tx_count);
        if (bytes[0] !== 8'h52 || bytes[1] !== 8'ha6) begin $display("FAIL I2C byte transfer"); $fatal; end
        if (ack_count != 2 || dut.tx_count < 1 || dut.tx_fifo[0] !== 8'h02) begin $display("FAIL I2C acknowledge status"); $fatal; end
        if (!stretch_once) begin $display("FAIL clock-stretch scenario did not occur"); $fatal; end
        $display("PASS i2c open-drain write with clock stretching");
        $finish;
    end
endmodule
