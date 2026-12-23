`timescale 1ns/1ps
`default_nettype none
module tb_ps2_tx;
    reg clk=0, rst_n=0, run=0;
    wire [7:0] pins_out, pins_oe;
    reg prog_we;
    reg [7:0] prog_addr;
    reg [15:0] prog_data;
    reg [15:0] image [0:255];
    reg frame_bits [0:15];
    integer bit_count;
    integer i;
    reg [7:0] decoded;
    reg parity;
    always #10 clk=~clk;

    chronowire_engine dut(
        .clk(clk), .rst_n(rst_n), .run(run), .pins_in(8'hff),
        .pins_out(pins_out), .pins_oe(pins_oe),
        .prog_we(prog_we), .prog_addr(prog_addr), .prog_data(prog_data),
        .host_rx_we(1'b0), .host_rx_data(8'd0), .host_rx_full(),
        .host_tx_rd(1'b0), .host_tx_data(), .host_tx_empty(),
        .running(), .pc_out(), .event_out(), .event_in(16'd0)
    );
`include "engine_load.vh"

    // Pull-ups model the open-drain PS/2 bus. A bit is low only when the
    // engine enables its open-drain driver; otherwise it floats high.
    wire ps2_data = pins_oe[0] ? pins_out[0] : 1'b1;
    wire ps2_clk  = pins_oe[1] ? pins_out[1] : 1'b1;

    // PS/2 receivers sample DATA on the falling CLOCK edge.
    always @(negedge ps2_clk) begin
        if (bit_count < 16) begin
            frame_bits[bit_count] = ps2_data;
            bit_count = bit_count + 1;
        end
    end

    initial begin
        bit_count = 0;
        $readmemh("ps2_tx.hex", image);
        repeat(4) @(posedge clk); rst_n=1;
        repeat(2) @(posedge clk); load_image(160);
        @(negedge clk);
        dut.rx_fifo[0] = 8'ha5;
        dut.rx_count = 1;
        run=1;
        repeat(1000) @(posedge clk);
        decoded = 8'h00;
        for (i = 0; i < 8; i = i + 1) decoded[i] = frame_bits[i+1];
        parity = ^{8'h00, frame_bits[9]};
        parity = ^{decoded[0],decoded[1],decoded[2],decoded[3],decoded[4],decoded[5],decoded[6],decoded[7],frame_bits[9]};
        $display("PS2 bits=%0d decoded=%02x parity=%0d stop=%0d", bit_count, decoded, parity, frame_bits[10]);
        if (bit_count != 11) begin $display("FAIL PS/2 bit count"); $fatal; end
        if (frame_bits[0] !== 1'b0) begin $display("FAIL PS/2 start bit"); $fatal; end
        if (decoded !== 8'ha5) begin $display("FAIL PS/2 data byte"); $fatal; end
        if (parity !== 1'b1) begin $display("FAIL PS/2 odd parity"); $fatal; end
        if (frame_bits[10] !== 1'b1) begin $display("FAIL PS/2 stop bit"); $fatal; end
        $display("PASS ps2 open-drain transmit frame");
        $finish;
    end
endmodule
