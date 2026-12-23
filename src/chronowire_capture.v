/*
 * Chronowire timestamped edge capture and trigger/fault helper.
 *
 * Trace records are 32 bits: timestamp[27:0], pin[2:0], level. One shared
 * 256x16 IHP SRAM stores each record as two consecutive 16-bit halfwords,
 * giving 128 trace entries. Writes take two core clocks per edge. Hosts must
 * disable capture before reading consistent trace data; while quiescent the
 * selected record is continuously refreshed into a read cache.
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

    wire [31:0] trace_record = {timestamp, edge_pin, edge_level};

    // Two-write capture sequence: low halfword first, then the registered high
    // halfword at the next clock. An edge arriving exactly one clock after
    // another is not captured in this first implementation; protocol-edge
    // rates intended for the analyzer are normally far below one per clock.
    reg high_write_pending;
    reg [6:0] high_write_index;
    reg [15:0] high_write_data;

    wire start_edge_write = enable && edge_found && !high_write_pending;
    wire mem_wen = high_write_pending || start_edge_write;
    wire [7:0] mem_write_addr = high_write_pending ? {high_write_index, 1'b1} : {wr_ptr[6:0], 1'b0};
    wire [15:0] mem_write_data = high_write_pending ? high_write_data : trace_record[15:0];

    // Host read cache pipeline. State 0 issues the low-half read, state 1
    // issues the high-half read while capturing low data, and state 2 captures
    // high data. Writes temporarily take the single port. At host SPI speeds
    // this few-core-cycle latency is invisible.
    reg [1:0] read_state;
    reg [15:0] read_lo;
    reg [15:0] read_hi;
    wire [7:0] mem_read_addr = (read_state == 2'd0) ? {trace_addr[6:0], 1'b0} : {trace_addr[6:0], 1'b1};
    wire mem_ren = !mem_wen;
    wire mem_men = mem_wen || mem_ren;
    wire [7:0] mem_addr = mem_wen ? mem_write_addr : mem_read_addr;
    wire [15:0] mem_dout;
    wire [15:0] trace_data_word;

    // LibreLane-only x4 buffers keep every SRAM input within its 30/70%
    // transition limit and give every SRAM output exactly one nearby sink.
    // Simulation uses plain wires, so behavior and timing are unchanged.
    wire mem_ren_pin;
    wire mem_men_pin;
    wire mem_wen_pin;
    wire [7:0] mem_addr_pin;
    wire [15:0] mem_din_pin;
`ifdef __librelane__
    sg13cmos5l_buf_4 u_ren_drv (.A(mem_ren), .X(mem_ren_pin));
    sg13cmos5l_buf_4 u_men_drv (.A(mem_men), .X(mem_men_pin));
    sg13cmos5l_buf_4 u_wen_drv (.A(mem_wen), .X(mem_wen_pin));
    sg13cmos5l_buf_4 u_addr_drv_0 (.A(mem_addr[0]), .X(mem_addr_pin[0]));
    sg13cmos5l_buf_4 u_addr_drv_1 (.A(mem_addr[1]), .X(mem_addr_pin[1]));
    sg13cmos5l_buf_4 u_addr_drv_2 (.A(mem_addr[2]), .X(mem_addr_pin[2]));
    sg13cmos5l_buf_4 u_addr_drv_3 (.A(mem_addr[3]), .X(mem_addr_pin[3]));
    sg13cmos5l_buf_4 u_addr_drv_4 (.A(mem_addr[4]), .X(mem_addr_pin[4]));
    sg13cmos5l_buf_4 u_addr_drv_5 (.A(mem_addr[5]), .X(mem_addr_pin[5]));
    sg13cmos5l_buf_4 u_addr_drv_6 (.A(mem_addr[6]), .X(mem_addr_pin[6]));
    sg13cmos5l_buf_4 u_addr_drv_7 (.A(mem_addr[7]), .X(mem_addr_pin[7]));
    sg13cmos5l_buf_4 u_din_drv_0 (.A(mem_write_data[0]), .X(mem_din_pin[0]));
    sg13cmos5l_buf_4 u_din_drv_1 (.A(mem_write_data[1]), .X(mem_din_pin[1]));
    sg13cmos5l_buf_4 u_din_drv_2 (.A(mem_write_data[2]), .X(mem_din_pin[2]));
    sg13cmos5l_buf_4 u_din_drv_3 (.A(mem_write_data[3]), .X(mem_din_pin[3]));
    sg13cmos5l_buf_4 u_din_drv_4 (.A(mem_write_data[4]), .X(mem_din_pin[4]));
    sg13cmos5l_buf_4 u_din_drv_5 (.A(mem_write_data[5]), .X(mem_din_pin[5]));
    sg13cmos5l_buf_4 u_din_drv_6 (.A(mem_write_data[6]), .X(mem_din_pin[6]));
    sg13cmos5l_buf_4 u_din_drv_7 (.A(mem_write_data[7]), .X(mem_din_pin[7]));
    sg13cmos5l_buf_4 u_din_drv_8 (.A(mem_write_data[8]), .X(mem_din_pin[8]));
    sg13cmos5l_buf_4 u_din_drv_9 (.A(mem_write_data[9]), .X(mem_din_pin[9]));
    sg13cmos5l_buf_4 u_din_drv_10 (.A(mem_write_data[10]), .X(mem_din_pin[10]));
    sg13cmos5l_buf_4 u_din_drv_11 (.A(mem_write_data[11]), .X(mem_din_pin[11]));
    sg13cmos5l_buf_4 u_din_drv_12 (.A(mem_write_data[12]), .X(mem_din_pin[12]));
    sg13cmos5l_buf_4 u_din_drv_13 (.A(mem_write_data[13]), .X(mem_din_pin[13]));
    sg13cmos5l_buf_4 u_din_drv_14 (.A(mem_write_data[14]), .X(mem_din_pin[14]));
    sg13cmos5l_buf_4 u_din_drv_15 (.A(mem_write_data[15]), .X(mem_din_pin[15]));
    sg13cmos5l_buf_4 u_dout_buf_0 (.A(mem_dout[0]), .X(trace_data_word[0]));
    sg13cmos5l_buf_4 u_dout_buf_1 (.A(mem_dout[1]), .X(trace_data_word[1]));
    sg13cmos5l_buf_4 u_dout_buf_2 (.A(mem_dout[2]), .X(trace_data_word[2]));
    sg13cmos5l_buf_4 u_dout_buf_3 (.A(mem_dout[3]), .X(trace_data_word[3]));
    sg13cmos5l_buf_4 u_dout_buf_4 (.A(mem_dout[4]), .X(trace_data_word[4]));
    sg13cmos5l_buf_4 u_dout_buf_5 (.A(mem_dout[5]), .X(trace_data_word[5]));
    sg13cmos5l_buf_4 u_dout_buf_6 (.A(mem_dout[6]), .X(trace_data_word[6]));
    sg13cmos5l_buf_4 u_dout_buf_7 (.A(mem_dout[7]), .X(trace_data_word[7]));
    sg13cmos5l_buf_4 u_dout_buf_8 (.A(mem_dout[8]), .X(trace_data_word[8]));
    sg13cmos5l_buf_4 u_dout_buf_9 (.A(mem_dout[9]), .X(trace_data_word[9]));
    sg13cmos5l_buf_4 u_dout_buf_10 (.A(mem_dout[10]), .X(trace_data_word[10]));
    sg13cmos5l_buf_4 u_dout_buf_11 (.A(mem_dout[11]), .X(trace_data_word[11]));
    sg13cmos5l_buf_4 u_dout_buf_12 (.A(mem_dout[12]), .X(trace_data_word[12]));
    sg13cmos5l_buf_4 u_dout_buf_13 (.A(mem_dout[13]), .X(trace_data_word[13]));
    sg13cmos5l_buf_4 u_dout_buf_14 (.A(mem_dout[14]), .X(trace_data_word[14]));
    sg13cmos5l_buf_4 u_dout_buf_15 (.A(mem_dout[15]), .X(trace_data_word[15]));
`else
    assign mem_ren_pin = mem_ren;
    assign mem_men_pin = mem_men;
    assign mem_wen_pin = mem_wen;
    assign mem_addr_pin = mem_addr;
    assign mem_din_pin = mem_write_data;
    assign trace_data_word = mem_dout;
`endif
    RM_IHPSG13_1P_256x16_c2_bm_bist u_trace_sram (
        .A_CLK(clk), .A_MEN(mem_men_pin), .A_WEN(mem_wen_pin), .A_REN(mem_ren_pin),
        .A_ADDR(mem_addr_pin),
        .A_DIN(mem_din_pin), .A_DLY(1'b1), .A_DOUT(mem_dout), .A_BM(16'hffff),
        .A_BIST_CLK(1'b0), .A_BIST_EN(1'b0), .A_BIST_MEN(1'b0), .A_BIST_WEN(1'b0),
        .A_BIST_REN(1'b0), .A_BIST_ADDR(8'd0), .A_BIST_DIN(16'd0), .A_BIST_BM(16'd0)
    );

    wire [31:0] trace_word = {read_hi, read_lo};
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
            high_write_pending <= 1'b0;
            high_write_index <= 7'd0;
            high_write_data <= 16'd0;
            read_state <= 2'd0;
            read_lo <= 16'd0;
            read_hi <= 16'd0;
        end else begin
            timestamp <= timestamp + 28'd1;
            pins_d <= pins_in;

            if (high_write_pending) begin
                high_write_pending <= 1'b0;
            end else if (start_edge_write) begin
                high_write_pending <= 1'b1;
                high_write_index <= wr_ptr[6:0];
                high_write_data <= trace_record[31:16];
                wr_ptr <= (wr_ptr[6:0] == 7'd127) ? 8'd0 : (wr_ptr + 8'd1);
                capture_count <= capture_count + 8'd1;
                if (wr_ptr[6:0] == 7'd127) overflow <= 1'b1;
            end

            if (!mem_wen) begin
                case (read_state)
                    2'd0: begin
                        read_state <= 2'd1;
                    end
                    2'd1: begin
                        read_lo <= trace_data_word;
                        read_state <= 2'd2;
                    end
                    default: begin
                        read_hi <= trace_data_word;
                        read_state <= 2'd0;
                    end
                endcase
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
