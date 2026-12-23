/*
 * Chronowire timestamped edge capture and trigger/fault helper.
 *
 * Trace records are 32 bits: timestamp[27:0], pin[2:0], level. At 50 MHz
 * the timestamp wraps after about 5.37 seconds, while the low bits preserve
 * cycle resolution. Two 256x16 IHP SRAM macros store the low and high halves
 * of each record. Capture writes have priority over host reads; hosts must
 * disable capture before reading consistent trace data.
 * SPDX-License-Identifier: Apache-2.0
 */
`default_nettype none

module chronowire_capture (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        enable,
    input  wire [7:0]  pins_in,
    input  wire [7:0]  trigger_mask,
    input  wire [7:0]  trigger_edges,
    input  wire [7:0]  fault_mask,
    input  wire [7:0]  fault_clocks,
    input  wire        fault_enable,
    input  wire [7:0]  trace_addr,
    input  wire [1:0]  trace_lane,
    output wire [7:0]  trace_data,
    output wire [7:0]  trace_wr_ptr,
    output reg         triggered,
    output reg         fault_active,
    output reg         overflow,
    output reg  [7:0]  capture_count
);
    reg [7:0] pins_d;
    reg [27:0] timestamp;
    reg [7:0] wr_ptr;
    reg [7:0] fault_countdown;

    wire [7:0] rose = pins_in & ~pins_d;
    wire [7:0] fell = ~pins_in & pins_d;
    wire [7:0] any_edge = rose | fell;
    wire [7:0] trigger_hit = trigger_mask & ((trigger_edges & rose) | (~trigger_edges & fell));

    reg [2:0] edge_pin;
    reg edge_level;
    reg edge_found;
    integer edge_index;
    always @* begin
        edge_pin = 3'd0;
        edge_level = 1'b0;
        edge_found = 1'b0;
        for (edge_index = 0; edge_index < 8; edge_index = edge_index + 1) begin
            if (any_edge[edge_index] && !edge_found) begin
                edge_pin = edge_index[2:0];
                edge_level = pins_in[edge_index];
                edge_found = 1'b1;
            end
        end
    end

    wire trace_write = enable && edge_found;
    wire [31:0] trace_record = {timestamp, edge_pin, edge_level};
    wire [31:0] trace_word;

    // Both halves share control/address. A write edge uses the single port;
    // otherwise the host-selected record is continuously read.
    wire mem_wen = trace_write;
    wire mem_ren = !trace_write;
    wire mem_men = mem_wen || mem_ren;

    RM_IHPSG13_1P_256x16_c2_bm_bist u_trace_lo (
        .A_CLK(clk), .A_MEN(mem_men), .A_WEN(mem_wen), .A_REN(mem_ren),
        .A_ADDR(trace_write ? wr_ptr : trace_addr),
        .A_DIN(trace_record[15:0]), .A_DLY(1'b1), .A_DOUT(trace_word[15:0]), .A_BM(16'hffff),
        .A_BIST_CLK(1'b0), .A_BIST_EN(1'b0), .A_BIST_MEN(1'b0), .A_BIST_WEN(1'b0),
        .A_BIST_REN(1'b0), .A_BIST_ADDR(8'd0), .A_BIST_DIN(16'd0), .A_BIST_BM(16'd0)
    );

    RM_IHPSG13_1P_256x16_c2_bm_bist u_trace_hi (
        .A_CLK(clk), .A_MEN(mem_men), .A_WEN(mem_wen), .A_REN(mem_ren),
        .A_ADDR(trace_write ? wr_ptr : trace_addr),
        .A_DIN(trace_record[31:16]), .A_DLY(1'b1), .A_DOUT(trace_word[31:16]), .A_BM(16'hffff),
        .A_BIST_CLK(1'b0), .A_BIST_EN(1'b0), .A_BIST_MEN(1'b0), .A_BIST_WEN(1'b0),
        .A_BIST_REN(1'b0), .A_BIST_ADDR(8'd0), .A_BIST_DIN(16'd0), .A_BIST_BM(16'd0)
    );

    assign trace_data = (trace_lane == 2'd0) ? trace_word[7:0] :
                        (trace_lane == 2'd1) ? trace_word[15:8] :
                        (trace_lane == 2'd2) ? trace_word[23:16] : trace_word[31:24];
    assign trace_wr_ptr = wr_ptr;

    always @(posedge clk) begin
        if (!rst_n) begin
            pins_d <= 8'd0;
            timestamp <= 28'd0;
            wr_ptr <= 8'd0;
            capture_count <= 8'd0;
            triggered <= 1'b0;
            overflow <= 1'b0;
            fault_active <= 1'b0;
            fault_countdown <= 8'd0;
        end else begin
            timestamp <= timestamp + 28'd1;
            pins_d <= pins_in;

            if (trace_write) begin
                wr_ptr <= wr_ptr + 8'd1;
                capture_count <= capture_count + 8'd1;
                if (capture_count == 8'hff) overflow <= 1'b1;
            end

            if (!enable) begin
                triggered <= 1'b0;
            end else if (!triggered && trigger_hit != 0) begin
                triggered <= 1'b1;
                if (fault_enable && fault_mask != 0) begin
                    fault_active <= 1'b1;
                    fault_countdown <= fault_clocks;
                end
            end else if (fault_active) begin
                if (fault_countdown <= 8'd1) begin
                    fault_active <= 1'b0;
                    fault_countdown <= 8'd0;
                end else begin
                    fault_countdown <= fault_countdown - 8'd1;
                end
            end
        end
    end
endmodule
