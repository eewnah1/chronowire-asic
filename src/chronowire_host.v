/*
 * Oversampled SPI host command interface for Chronowire.
 * SPI mode 0, MSB first. Commands:
 *   01 aa dd       write CSR
 *   02 aa xx...    read CSR/status stream
 *   10+engine aa hi lo ...  write program words, auto-incrementing
 *   20+engine 00 dd ...     write host-to-engine data FIFO
 *   30+engine 00 xx ...     read engine-to-host data FIFO stream
 * SPDX-License-Identifier: Apache-2.0
 */
`default_nettype none

module chronowire_host (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        sclk,
    input  wire        mosi,
    input  wire        cs_n,
    output wire        miso,

    output wire [3:0]  engine_run,
    output reg  [7:0]  pin_owner_lo,
    output reg  [7:0]  pin_owner_hi,
    output wire        capture_enable,
    output wire        fault_enable,
    output reg  [7:0]  trigger_mask,
    output reg  [7:0]  trigger_edges,
    output reg  [7:0]  fault_mask,
    output reg  [7:0]  fault_clocks,

    output reg  [3:0]  prog_we,
    output reg  [7:0]  prog_addr,
    output reg  [15:0] prog_data,

    output reg  [3:0]  rx_we,
    output reg  [7:0]  rx_data,
    input  wire [3:0]  rx_full,
    output reg  [3:0]  tx_rd,
    input  wire [3:0]  tx_empty,
    input  wire [7:0]  tx_data0,
    input  wire [7:0]  tx_data1,
    input  wire [7:0]  tx_data2,
    input  wire [7:0]  tx_data3,
    output wire [7:0]  read_data,
    output wire        irq,
    input  wire [7:0]  status_in,
    output reg  [7:0]  trace_addr,
    output reg  [1:0]  trace_lane,
    input  wire [7:0]  trace_data,
    input  wire [7:0]  trace_wr_ptr,
    input  wire [7:0]  capture_count
);
    reg [2:0] sclk_sync, csn_sync, mosi_sync;
    always @(posedge clk) begin
        if (!rst_n) begin
            sclk_sync <= 3'd0;
            csn_sync <= 3'b111;
            mosi_sync <= 3'd0;
        end else begin
            sclk_sync <= {sclk_sync[1:0], sclk};
            csn_sync <= {csn_sync[1:0], cs_n};
            mosi_sync <= {mosi_sync[1:0], mosi};
        end
    end

    wire sclk_rose = (sclk_sync[2:1] == 2'b01);
    wire sclk_fell = (sclk_sync[2:1] == 2'b10);
    wire selected = (csn_sync[2] == 1'b0);

    reg [7:0] control;
    reg [7:0] cmd;
    reg [7:0] addr;
    reg [7:0] byte_count;
    reg [2:0] bit_count;
    reg [7:0] rx_shift;
    reg [7:0] tx_shift;
    reg reading;
    reg prog_high_half;
    reg prog_advance;
    reg [7:0] prog_high_byte;

    assign engine_run = control[3:0];
    assign capture_enable = control[4];
    assign fault_enable = control[5];
    assign irq = |status_in[7:2];

    function [7:0] csr_read;
        input [7:0] a;
        begin
            case (a)
                8'h00: csr_read = control;
                8'h01: csr_read = status_in;
                8'h02: csr_read = pin_owner_lo;
                8'h03: csr_read = pin_owner_hi;
                8'h08: csr_read = trigger_mask;
                8'h09: csr_read = trigger_edges;
                8'h0a: csr_read = fault_mask;
                8'h0b: csr_read = fault_clocks;
                8'h0c: csr_read = trace_addr;
                8'h0d: csr_read = {6'd0, trace_lane};
                8'h0e: csr_read = trace_data;
                8'h0f: csr_read = capture_count;
                8'h10: csr_read = {rx_full, tx_empty};
                8'h11: csr_read = trace_wr_ptr;
                default: csr_read = 8'h00;
            endcase
        end
    endfunction

    function [7:0] engine_tx_data;
        input [1:0] eng;
        begin
            case (eng)
                2'd0: engine_tx_data = tx_data0;
                2'd1: engine_tx_data = tx_data1;
                2'd2: engine_tx_data = tx_data2;
                default: engine_tx_data = tx_data3;
            endcase
        end
    endfunction

    assign read_data = (cmd == 8'h02) ? csr_read(addr) :
                       (cmd[7:4] == 4'h3) ? engine_tx_data(cmd[1:0]) : 8'h00;
    assign miso = reading ? tx_shift[7] : 1'b0;

    task csr_write;
        input [7:0] a;
        input [7:0] d;
        begin
            case (a)
                8'h00: control <= d;
                8'h02: pin_owner_lo <= d;
                8'h03: pin_owner_hi <= d;
                8'h08: trigger_mask <= d;
                8'h09: trigger_edges <= d;
                8'h0a: fault_mask <= d;
                8'h0b: fault_clocks <= d;
                8'h0c: trace_addr <= d;
                8'h0d: trace_lane <= d[1:0];
                default: begin end
            endcase
        end
    endtask

    always @(posedge clk) begin
        if (!rst_n) begin
            control <= 8'd0;
            pin_owner_lo <= 8'd0;
            pin_owner_hi <= 8'd0;
            trigger_mask <= 8'd0;
            trigger_edges <= 8'd0;
            fault_mask <= 8'd0;
            fault_clocks <= 8'd1;
            trace_addr <= 8'd0;
            trace_lane <= 2'd0;
            cmd <= 8'd0;
            addr <= 8'd0;
            byte_count <= 8'd0;
            bit_count <= 3'd0;
            rx_shift <= 8'd0;
            tx_shift <= 8'd0;
            reading <= 1'b0;
            prog_high_half <= 1'b0;
            prog_advance <= 1'b0;
            prog_high_byte <= 8'd0;
            prog_we <= 4'd0;
            prog_addr <= 8'd0;
            prog_data <= 16'd0;
            rx_we <= 4'd0;
            rx_data <= 8'd0;
            tx_rd <= 4'd0;
        end else begin
            prog_we <= 4'd0;
            rx_we <= 4'd0;
            tx_rd <= 4'd0;
            if (prog_advance) begin
                prog_addr <= prog_addr + 8'd1;
                prog_advance <= 1'b0;
            end

            if (!selected) begin
                bit_count <= 3'd0;
                byte_count <= 8'd0;
                rx_shift <= 8'd0;
                reading <= 1'b0;
                prog_high_half <= 1'b0;
            end else begin
                if (sclk_fell && reading) begin
                    tx_shift <= {tx_shift[6:0], 1'b0};
                end

                if (sclk_rose) begin
                    rx_shift <= {rx_shift[6:0], mosi_sync[2]};
                    if (bit_count == 3'd7) begin
                        bit_count <= 3'd0;
                        byte_count <= byte_count + 8'd1;
                        if (byte_count == 8'd0) begin
                            cmd <= {rx_shift[6:0], mosi_sync[2]};
                        end else if (byte_count == 8'd1) begin
                            addr <= {rx_shift[6:0], mosi_sync[2]};
                            prog_addr <= {rx_shift[6:0], mosi_sync[2]};
                            prog_high_half <= 1'b0;
                            if (cmd == 8'h02) begin
                                tx_shift <= csr_read({rx_shift[6:0], mosi_sync[2]});
                                reading <= 1'b1;
                            end else if (cmd[7:4] == 4'h3) begin
                                tx_shift <= engine_tx_data(cmd[1:0]);
                                reading <= 1'b1;
                            end else begin
                                reading <= 1'b0;
                            end
                        end else begin
                            if (cmd == 8'h01) begin
                                csr_write(addr, {rx_shift[6:0], mosi_sync[2]});
                            end else if (cmd[7:4] == 4'h1) begin
                                if (!prog_high_half) begin
                                    prog_high_byte <= {rx_shift[6:0], mosi_sync[2]};
                                    prog_high_half <= 1'b1;
                                end else begin
                                    prog_data <= {prog_high_byte, {rx_shift[6:0], mosi_sync[2]}};
                                    prog_we <= (4'b0001 << cmd[1:0]);
                                    prog_advance <= 1'b1;
                                    prog_high_half <= 1'b0;
                                end
                            end else if (cmd[7:4] == 4'h2) begin
                                rx_data <= {rx_shift[6:0], mosi_sync[2]};
                                rx_we <= (4'b0001 << cmd[1:0]);
                            end else if (cmd[7:4] == 4'h3) begin
                                tx_rd <= (4'b0001 << cmd[1:0]);
                                tx_shift <= engine_tx_data(cmd[1:0]);
                                reading <= 1'b1;
                            end
                        end
                    end else begin
                        bit_count <= bit_count + 3'd1;
                    end
                end
            end
        end
    end
endmodule
