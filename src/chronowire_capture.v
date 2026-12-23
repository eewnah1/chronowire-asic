/*
 * Chronowire timestamped edge capture and trigger/fault helper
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
    output reg         triggered,
    output reg         fault_active,
    output reg         overflow,
    output reg  [7:0]  capture_count,
    output wire [39:0] newest_record
);
    reg [7:0] pins_d;
    reg [31:0] timestamp;
    reg [39:0] records [0:255];
    reg [7:0] wr_ptr;
    reg [7:0] fault_countdown;
    reg [2:0] edge_pin;
    reg edge_level;

    wire [7:0] rose = pins_in & ~pins_d;
    wire [7:0] fell = ~pins_in & pins_d;
    wire [7:0] any_edge = rose | fell;
    wire [7:0] trigger_hit = trigger_mask & ((trigger_edges & rose) | (~trigger_edges & fell));

    assign newest_record = records[(wr_ptr - 8'd1)];

    integer i;
    integer first_edge;
    always @(posedge clk) begin
        if (!rst_n) begin
            pins_d <= 8'd0;
            timestamp <= 32'd0;
            wr_ptr <= 8'd0;
            capture_count <= 8'd0;
            triggered <= 1'b0;
            overflow <= 1'b0;
            fault_active <= 1'b0;
            fault_countdown <= 8'd0;
        end else begin
            timestamp <= timestamp + 32'd1;
            pins_d <= pins_in;

            if (enable && any_edge != 0) begin
                first_edge = 0;
                edge_pin = 3'd0;
                edge_level = 1'b0;
                for (i = 0; i < 8; i = i + 1) begin
                    if (any_edge[i] && first_edge == 0) begin
                        first_edge = i + 1;
                        edge_pin = i[2:0];
                        edge_level = pins_in[i];
                    end
                end
                records[wr_ptr] <= {timestamp, edge_pin, edge_level, 4'd0};
                wr_ptr <= wr_ptr + 8'd1;
                capture_count <= capture_count + 8'd1;
                if (capture_count == 8'hff) overflow <= 1'b1;
            end

            if (enable && trigger_hit != 0) begin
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
