`timescale 1ns/1ps
`default_nettype none
module tb_spi_master;
    reg clk=0, rst_n=0, run=0;
    reg [7:0] pins_in;
    wire [7:0] pins_out, pins_oe;
    reg [7:0] slave_response;
    reg [7:0] slave_shift;
    reg [7:0] slave_received;
    integer slave_bits;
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


    // Independent mode-0 SPI slave model. It changes MISO after falling SCLK
    // edges and captures MOSI on rising SCLK edges while CS_N is low.
    always @(negedge pins_out[3]) begin
        slave_shift = slave_response;
        slave_received = 8'h00;
        slave_bits = 0;
        pins_in[1] = slave_shift[7];
    end

    always @(negedge pins_out[2]) begin
        if (!pins_out[3]) begin
            slave_shift = {slave_shift[6:0], 1'b0};
            pins_in[1] = slave_shift[7];
        end
    end

    always @(posedge pins_out[2]) begin
        if (!pins_out[3]) begin
            slave_received = {slave_received[6:0], pins_out[0]};
            slave_bits = slave_bits + 1;
        end
    end

    initial begin
        pins_in = 8'hff;
        slave_response = 8'h3c;
        slave_shift = 8'h00;
        slave_received = 8'h00;
        slave_bits = 0;
        $readmemh("spi_master.hex", image);
        repeat(4) @(posedge clk); rst_n=1;
        repeat(2) @(posedge clk); load_image(80);
        @(negedge clk);
        dut.rx_fifo[0] = 8'ha5;
        dut.rx_count = 1;
        run=1;
        repeat(650) @(posedge clk);
        $display("SPI rx=%02x slave_rx=%02x bits=%0d count=%0d", dut.tx_fifo[0], slave_received, slave_bits, dut.tx_count);
        if (dut.tx_count < 1) begin $display("FAIL missing SPI response"); $fatal; end
        if (dut.tx_fifo[0] !== 8'h3c) begin $display("FAIL SPI controller receive"); $fatal; end
        if (slave_received !== 8'ha5 || slave_bits != 8) begin $display("FAIL SPI slave receive"); $fatal; end
        $display("PASS spi mode0 full duplex");
        $finish;
    end
endmodule
