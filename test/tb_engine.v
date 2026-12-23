`timescale 1ns/1ps
`default_nettype none
module tb_engine;
    reg clk=0, rst_n=0, run=0;
    wire [7:0] pins_out, pins_oe;
    integer cycles=0;
    reg prog_we;
    reg [7:0] prog_addr;
    reg [15:0] prog_data;
    reg [15:0] image [0:255];
    always #10 clk = ~clk;
    always @(posedge clk) cycles <= cycles+1;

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
        $readmemh("blink.hex", image);
        repeat(4) @(posedge clk); rst_n=1;
        repeat(2) @(posedge clk); load_image(80); run=1;
        repeat(180) @(posedge clk);
        $display("FINISH pins_out=%02x pins_oe=%02x pc=%02x", pins_out, pins_oe, dut.pc);
        if (dut.pc !== 8'h0a || pins_out[0] !== 1'b0 || pins_oe[0] !== 1'b1) begin
            $display("FAIL engine smoke state");
            $fatal;
        end
        $display("PASS engine smoke");
        $finish;
    end
endmodule
