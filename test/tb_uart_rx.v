`timescale 1ns/1ps
`default_nettype none
module tb_uart_rx;
    reg clk=0, rst_n=0, run=0;
    reg [7:0] pins_in;
    wire [7:0] pins_out, pins_oe;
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


    task uart_bit(input bit value);
        begin
            @(negedge clk); pins_in[1] = value;
            repeat(32) @(negedge clk);
        end
    endtask

    task uart_byte(input [7:0] value);
        integer bit_index;
        begin
            uart_bit(1'b0);
            for (bit_index=0; bit_index<8; bit_index=bit_index+1)
                uart_bit(value[bit_index]);
            uart_bit(1'b1);
        end
    endtask

    initial begin
        pins_in = 8'hff;
        $readmemh("uart_rx.hex", image);
        repeat(4) @(posedge clk); rst_n=1;
        repeat(2) @(posedge clk); load_image(80); run=1;
        repeat(10) @(negedge clk);
        uart_byte(8'h55);
        repeat(3) @(negedge clk);
        uart_byte(8'ha5);
        repeat(3) @(negedge clk);
        uart_byte(8'h00);
        repeat(3) @(negedge clk);
        uart_byte(8'hff);
        repeat(80) @(posedge clk);
        $display("RX count=%0d bytes=%02x %02x %02x %02x", dut.tx_count,
                 dut.tx_fifo[0], dut.tx_fifo[1], dut.tx_fifo[2], dut.tx_fifo[3]);
        if (dut.tx_count < 4) begin $display("FAIL missing UART bytes"); $fatal; end
        if (dut.tx_fifo[0] !== 8'h55 || dut.tx_fifo[1] !== 8'ha5 ||
            dut.tx_fifo[2] !== 8'h00 || dut.tx_fifo[3] !== 8'hff) begin
            $display("FAIL UART decode mismatch"); $fatal;
        end
        $display("PASS uart rx decode");
        $finish;
    end
endmodule
