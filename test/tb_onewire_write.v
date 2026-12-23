`timescale 1ns/1ps
`default_nettype none
module tb_onewire_write;
    reg clk=0, rst_n=0, run=0;
    wire [7:0] pins_out, pins_oe;
    wire [7:0] pins_in;
    reg prog_we;
    reg [7:0] prog_addr;
    reg [15:0] prog_data;
    reg [15:0] image [0:255];
    reg slave_drive;
    integer last_edge;
    integer low_start;
    always #10 clk=~clk;

    // Open-drain bus with a pull-up. The engine drives low by enabling pin 0;
    // the independent slave model can also pull the same wire low.
    wire bus = ((pins_oe[0] && !pins_out[0]) || slave_drive) ? 1'b0 : 1'b1;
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

    // Slave presence behavior: after a long reset low pulse ends, wait 30 us,
    // pull the bus low for 120 us, then release it.
    always @(negedge bus) begin
        low_start = $time;
    end
    always @(posedge bus) begin
        if (($time - low_start) > 400000) begin
            #30000 slave_drive = 1'b1;
            #120000 slave_drive = 1'b0;
        end
    end

    always @(bus) begin
        if (last_edge != 0) begin
            $display("W1EDGE cycle=%0d level=%b width_cycles=%0d", $time/20, bus, ($time-last_edge)/20);
        end
        last_edge = $time;
    end

    initial begin
        slave_drive=0; last_edge=0; low_start=0;
        $readmemh("onewire_write.hex", image);
        repeat(4) @(posedge clk); rst_n=1;
        repeat(2) @(posedge clk); load_image(140);
        @(negedge clk);
        dut.rx_fifo[0] = 8'h33; // Skip ROM, written LSB first
        dut.rx_count = 1;
        run=1;
        repeat(70000) @(posedge clk);
        if (dut.event_out[0] !== 1'b1) begin $display("FAIL no 1-Wire presence detect"); $fatal; end
        $display("PASS onewire edge log complete");
        $finish;
    end
endmodule
