`timescale 1ns/1ps
`default_nettype none
module tb_uart_tx;
    reg clk=0, rst_n=0, run=0;
    wire [7:0] pins_out, pins_oe;
    reg prog_we;
    reg [7:0] prog_addr;
    reg [15:0] prog_data;
    reg [15:0] image [0:255];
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


    integer last_edge;
    integer edge_count;
    integer errors;
    integer width;
    always @(pins_out[0]) begin
        if (last_edge != 0) begin
            width = ($time - last_edge) / 20;
            edge_count = edge_count + 1;
            $display("EDGE %0d cycle=%0d level=%b width_cycles=%0d", edge_count, $time/20, pins_out[0], width);
            if (edge_count >= 3 && edge_count <= 11 && width != 32) errors = errors + 1;
        end
        last_edge = $time;
    end

    initial begin
        last_edge=0; edge_count=0; errors=0;
        $readmemh("uart_tx.hex", image);
        repeat(4) @(posedge clk); rst_n=1;
        repeat(2) @(posedge clk); load_image(80);
        @(negedge clk);
        dut.rx_fifo[0] = 8'h55;
        dut.rx_fifo[1] = 8'ha5;
        dut.rx_fifo[2] = 8'h00;
        dut.rx_fifo[3] = 8'hff;
        dut.rx_count = 4;
        run=1;
        repeat(1500) @(posedge clk);
        $display("UART edge_count=%0d errors=%0d", edge_count, errors);
        if (edge_count < 10) begin $display("FAIL too few edges"); $fatal; end
        if (errors != 0) begin $display("FAIL timing errors"); $fatal; end
        $display("PASS uart tx timing");
        $finish;
    end
endmodule
