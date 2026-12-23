`timescale 1ns/1ps
`default_nettype none
module tb_ws2812;
    reg clk=0, rst_n=0, run=0;
    wire [7:0] pins_out, pins_oe;
    reg prog_we;
    reg [7:0] prog_addr;
    reg [15:0] prog_data;
    reg [15:0] image [0:255];
    integer last_edge;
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
            $display("WEDGE cycle=%0d level=%b width_cycles=%0d", $time/20, pins_out[0], ($time-last_edge)/20);
        end
        last_edge = $time;
    end

    initial begin
        last_edge=0;
        $readmemh("ws2812.hex", image);
        repeat(4) @(posedge clk); rst_n=1;
        repeat(2) @(posedge clk); load_image(120);
        @(negedge clk);
        dut.rx_fifo[0] = 8'h80; // green
        dut.rx_fifo[1] = 8'h40; // red
        dut.rx_fifo[2] = 8'h20; // blue
        dut.rx_count = 3;
        run=1;
        repeat(4200) @(posedge clk);
        $display("PASS ws2812 edge log complete");
        $finish;
    end
endmodule
