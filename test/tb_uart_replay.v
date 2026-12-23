`timescale 1ns/1ps
`default_nettype none
module tb_uart_replay;
    reg clk=0, rst_n=0, run=0;
    wire [7:0] pins_out, pins_oe;
    reg prog_we;
    reg [7:0] prog_addr;
    reg [15:0] prog_data;
    reg [15:0] image [0:255];
    integer i;
    integer last_edge;
    integer edge_count;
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

    always @(pins_out[0]) begin
        if (last_edge != 0) begin
            edge_count = edge_count + 1;
            $display("EDGE %0d cycle=%0d level=%b width_cycles=%0d", edge_count, $time/20, pins_out[0], ($time-last_edge)/20);
        end
        last_edge = $time;
    end

    initial begin
        last_edge=0; edge_count=0;
        for (i=0;i<256;i=i+1) image[i]=16'hf000;
        $readmemh("output/uart_replay.hex", image);
        repeat(4) @(posedge clk); rst_n=1;
        repeat(2) @(posedge clk); load_image(80);
        @(negedge clk);
        run=1;
        repeat(500) @(posedge clk);
        if (edge_count < 2) begin $display("FAIL replay produced too few edges"); $fatal; end
        if (dut.active !== 1'b0) begin $display("FAIL replay did not halt"); $fatal; end
        $display("PASS replay edge log complete");
        $finish;
    end
endmodule
