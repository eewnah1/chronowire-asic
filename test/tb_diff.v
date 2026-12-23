`timescale 1ns/1ps
`default_nettype none
module tb_diff;
    reg clk=0, rst_n=0, run=0;
    wire [7:0] pins_out, pins_oe;
    reg prog_we;
    reg [7:0] prog_addr;
    reg [15:0] prog_data;
    reg [15:0] image [0:255];
    integer cycles;
    integer cycle;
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

    initial begin
        cycles = 220;
        if (!$value$plusargs("CYCLES=%d", cycles)) cycles = 220;
        $readmemh("diff.hex", image);
        repeat(4) @(posedge clk); rst_n=1;
        repeat(2) @(posedge clk); load_image(256);
        @(negedge clk);
        run=1;
        wait (dut.active === 1'b1);
        @(posedge clk); #1;
        for (cycle = 0; cycle < cycles; cycle = cycle + 1) begin
            $display("DIFF %0d pc=%02x out=%02x oe=%02x zero=%b event=%04x active=%b",
                cycle, dut.pc, pins_out, pins_oe, dut.zero, dut.event_out, dut.active);
            @(posedge clk); #1;
        end
        $display("DIFF DONE");
        $finish;
    end
endmodule
