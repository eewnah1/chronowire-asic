/*
 * Chronowire deterministic pin-timing engine
 *
 * Program storage is the IHP 256x16 single-port SRAM macro. The macro has
 * synchronous one-cycle reads, so the engine uses fetch-ahead: while the
 * instruction on the SRAM output is executed, the next program counter is
 * already presented to the SRAM. Every control transfer target is immediate,
 * so this costs no per-instruction cycles after a fixed startup latency.
 *
 * Host program writes are accepted only while run is low. Firmware loading
 * and execution are therefore mutually exclusive, matching the single-port
 * memory contract.
 * SPDX-License-Identifier: Apache-2.0
 */
`default_nettype none

module chronowire_engine #(
    parameter ENGINE_ID = 0
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        run,
    input  wire [7:0]  pins_in,
    output reg  [7:0]  pins_out,
    output reg  [7:0]  pins_oe,

    input  wire        prog_we,
    input  wire [7:0]  prog_addr,
    input  wire [15:0] prog_data,

    input  wire        host_rx_we,
    input  wire [7:0]  host_rx_data,
    output wire        host_rx_full,
    input  wire        host_tx_rd,
    output wire [7:0]  host_tx_data,
    output wire        host_tx_empty,

    output wire        running,
    output wire [7:0]  pc_out,
    output wire [15:0] event_out,
    input  wire [15:0] event_in
);

    reg [15:0] regs [0:7];
    reg [7:0] pc;
    reg active;
    reg run_d;
    reg booting;
    reg zero;
    reg [11:0] delay_count;

    reg [7:0] rx_fifo [0:15];
    reg [7:0] tx_fifo [0:15];
    reg [3:0] rx_wr, rx_rd, tx_wr, tx_rd;
    reg [4:0] rx_count, tx_count;

    assign host_rx_full = (rx_count == 16);
    assign host_tx_empty = (tx_count == 0);
    assign host_tx_data = tx_fifo[tx_rd];
    assign running = active;
    assign pc_out = pc;

    wire [15:0] instr;
    wire [3:0] opcode = instr[15:12];
    wire [2:0] rd = instr[10:8];
    wire [2:0] rs = instr[6:4];
    wire [3:0] alu_fn = instr[3:0];
    wire [7:0] imm8 = instr[7:0];
    wire [11:0] imm12 = instr[11:0];

    wire rx_empty = (rx_count == 0);
    wire tx_full = (tx_count == 16);
    wire engine_execute = active && (delay_count == 0);
    wire do_tx_push = engine_execute && (opcode == 4'hb) && !tx_full;
    wire do_rx_pop = engine_execute && (opcode == 4'hc) && !rx_empty;

    wire reg_is_zero = (rd == 3'd7) ? zero : (regs[rd] == 16'd0);

    reg [7:0] pc_next;
    always @* begin
        pc_next = pc;
        if (engine_execute) begin
            case (opcode)
                4'h7: pc_next = (pins_in[rd] == instr[0]) ? (pc + 8'd1) : pc;
                4'h8: pc_next = imm8;
                4'h9: pc_next = reg_is_zero ? imm8 : (pc + 8'd1);
                4'ha: pc_next = reg_is_zero ? (pc + 8'd1) : imm8;
                4'hb: pc_next = tx_full ? pc : (pc + 8'd1);
                4'hc: pc_next = rx_empty ? pc : (pc + 8'd1);
                default: pc_next = pc + 8'd1;
            endcase
        end
    end

    wire prog_write = prog_we && !run;
    wire [7:0] mem_addr = prog_write ? prog_addr : pc_next;
    wire mem_wen = prog_write;
    wire mem_ren = !prog_write && run;
    wire mem_men = mem_wen || mem_ren;

    wire [15:0] mem_dout;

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
    sg13cmos5l_buf_4 u_din_drv_0 (.A(prog_data[0]), .X(mem_din_pin[0]));
    sg13cmos5l_buf_4 u_din_drv_1 (.A(prog_data[1]), .X(mem_din_pin[1]));
    sg13cmos5l_buf_4 u_din_drv_2 (.A(prog_data[2]), .X(mem_din_pin[2]));
    sg13cmos5l_buf_4 u_din_drv_3 (.A(prog_data[3]), .X(mem_din_pin[3]));
    sg13cmos5l_buf_4 u_din_drv_4 (.A(prog_data[4]), .X(mem_din_pin[4]));
    sg13cmos5l_buf_4 u_din_drv_5 (.A(prog_data[5]), .X(mem_din_pin[5]));
    sg13cmos5l_buf_4 u_din_drv_6 (.A(prog_data[6]), .X(mem_din_pin[6]));
    sg13cmos5l_buf_4 u_din_drv_7 (.A(prog_data[7]), .X(mem_din_pin[7]));
    sg13cmos5l_buf_4 u_din_drv_8 (.A(prog_data[8]), .X(mem_din_pin[8]));
    sg13cmos5l_buf_4 u_din_drv_9 (.A(prog_data[9]), .X(mem_din_pin[9]));
    sg13cmos5l_buf_4 u_din_drv_10 (.A(prog_data[10]), .X(mem_din_pin[10]));
    sg13cmos5l_buf_4 u_din_drv_11 (.A(prog_data[11]), .X(mem_din_pin[11]));
    sg13cmos5l_buf_4 u_din_drv_12 (.A(prog_data[12]), .X(mem_din_pin[12]));
    sg13cmos5l_buf_4 u_din_drv_13 (.A(prog_data[13]), .X(mem_din_pin[13]));
    sg13cmos5l_buf_4 u_din_drv_14 (.A(prog_data[14]), .X(mem_din_pin[14]));
    sg13cmos5l_buf_4 u_din_drv_15 (.A(prog_data[15]), .X(mem_din_pin[15]));
    sg13cmos5l_buf_4 u_dout_buf_0 (.A(mem_dout[0]), .X(instr[0]));
    sg13cmos5l_buf_4 u_dout_buf_1 (.A(mem_dout[1]), .X(instr[1]));
    sg13cmos5l_buf_4 u_dout_buf_2 (.A(mem_dout[2]), .X(instr[2]));
    sg13cmos5l_buf_4 u_dout_buf_3 (.A(mem_dout[3]), .X(instr[3]));
    sg13cmos5l_buf_4 u_dout_buf_4 (.A(mem_dout[4]), .X(instr[4]));
    sg13cmos5l_buf_4 u_dout_buf_5 (.A(mem_dout[5]), .X(instr[5]));
    sg13cmos5l_buf_4 u_dout_buf_6 (.A(mem_dout[6]), .X(instr[6]));
    sg13cmos5l_buf_4 u_dout_buf_7 (.A(mem_dout[7]), .X(instr[7]));
    sg13cmos5l_buf_4 u_dout_buf_8 (.A(mem_dout[8]), .X(instr[8]));
    sg13cmos5l_buf_4 u_dout_buf_9 (.A(mem_dout[9]), .X(instr[9]));
    sg13cmos5l_buf_4 u_dout_buf_10 (.A(mem_dout[10]), .X(instr[10]));
    sg13cmos5l_buf_4 u_dout_buf_11 (.A(mem_dout[11]), .X(instr[11]));
    sg13cmos5l_buf_4 u_dout_buf_12 (.A(mem_dout[12]), .X(instr[12]));
    sg13cmos5l_buf_4 u_dout_buf_13 (.A(mem_dout[13]), .X(instr[13]));
    sg13cmos5l_buf_4 u_dout_buf_14 (.A(mem_dout[14]), .X(instr[14]));
    sg13cmos5l_buf_4 u_dout_buf_15 (.A(mem_dout[15]), .X(instr[15]));
`else
    assign mem_ren_pin = mem_ren;
    assign mem_men_pin = mem_men;
    assign mem_wen_pin = mem_wen;
    assign mem_addr_pin = mem_addr;
    assign mem_din_pin = prog_data;
    assign instr = mem_dout;
`endif
    RM_IHPSG13_1P_256x16_c2_bm_bist u_sram (
        .A_CLK(clk),
        .A_MEN(mem_men_pin),
        .A_WEN(mem_wen_pin),
        .A_REN(mem_ren_pin),
        .A_ADDR(mem_addr_pin),
        .A_DIN(mem_din_pin),
        .A_DLY(1'b1),
        .A_DOUT(mem_dout),
        .A_BM(16'hffff),
        .A_BIST_CLK(1'b0),
        .A_BIST_EN(1'b0),
        .A_BIST_MEN(1'b0),
        .A_BIST_WEN(1'b0),
        .A_BIST_REN(1'b0),
        .A_BIST_ADDR(8'd0),
        .A_BIST_DIN(16'd0),
        .A_BIST_BM(16'd0)
    );

    reg [15:0] alu_result;
    reg [15:0] event_value;

    assign event_out = event_value;

    integer i;
    always @(posedge clk) begin
        if (!rst_n) begin
            pc <= 8'd0;
            active <= 1'b0;
            run_d <= 1'b0;
            booting <= 1'b0;
            zero <= 1'b0;
            delay_count <= 12'd0;
            pins_out <= 8'd0;
            pins_oe <= 8'd0;
            rx_wr <= 4'd0; rx_rd <= 4'd0; rx_count <= 5'd0;
            tx_wr <= 4'd0; tx_rd <= 4'd0; tx_count <= 5'd0;
            event_value <= 16'd0;
            for (i = 0; i < 8; i = i + 1) regs[i] <= 16'd0;
        end else begin
            if (host_rx_we && !host_rx_full) begin
                rx_fifo[rx_wr] <= host_rx_data;
                rx_wr <= rx_wr + 4'd1;
            end
            if (host_tx_rd && !host_tx_empty) begin
                tx_rd <= tx_rd + 4'd1;
            end
            case ({host_rx_we && !host_rx_full, do_rx_pop})
                2'b10: rx_count <= rx_count + 5'd1;
                2'b01: rx_count <= rx_count - 5'd1;
                default: rx_count <= rx_count;
            endcase
            case ({do_tx_push, host_tx_rd && !host_tx_empty})
                2'b10: tx_count <= tx_count + 5'd1;
                2'b01: tx_count <= tx_count - 5'd1;
                default: tx_count <= tx_count;
            endcase

            if (!run) begin
                active <= 1'b0;
                run_d <= 1'b0;
                booting <= 1'b0;
                pc <= 8'd0;
                delay_count <= 12'd0;
            end else if (!run_d) begin
                run_d <= 1'b1;
                booting <= 1'b1;
                active <= 1'b0;
                pc <= 8'd0;
                delay_count <= 12'd0;
            end else if (booting) begin
                booting <= 1'b0;
                active <= 1'b1;
            end else if (!active) begin
                // Halted until the host drops and raises run.
            end else if (delay_count != 0) begin
                delay_count <= delay_count - 12'd1;
            end else begin
                case (opcode)
                    4'h0: begin  // DELAY imm12+1 total cycles
                        delay_count <= imm12;
                    end
                    4'h1: begin  // LDI rd, imm8
                        regs[rd] <= {8'd0, imm8};
                        zero <= (imm8 == 0);
                    end
                    4'h2: begin  // ALU rd, rs, fn
                        case (alu_fn)
                            4'h0: alu_result = regs[rs];
                            4'h1: alu_result = regs[rd] + regs[rs];
                            4'h2: alu_result = regs[rd] - regs[rs];
                            4'h3: alu_result = regs[rd] & regs[rs];
                            4'h4: alu_result = regs[rd] | regs[rs];
                            4'h5: alu_result = regs[rd] ^ regs[rs];
                            4'h6: alu_result = {regs[rd][14:0], 1'b0};
                            4'h7: alu_result = {1'b0, regs[rd][15:1]};
                            4'h8: alu_result = ~regs[rd];
                            default: alu_result = regs[rd];
                        endcase
                        regs[rd] <= alu_result;
                        zero <= (alu_result == 0);
                    end
                    4'h3: begin  // OUT immediate
                        pins_out <= imm8;
                    end
                    4'h4: begin  // OE immediate
                        pins_oe <= imm8;
                    end
                    4'h5: begin  // OUT register low byte
                        pins_out <= regs[rs][7:0];
                    end
                    4'h6: begin  // OE register low byte
                        pins_oe <= regs[rs][7:0];
                    end
                    4'h7: begin  // WAIT pin[index] == level
                    end
                    4'h8: begin  // JMP absolute
                    end
                    4'h9: begin  // JZ rd, absolute (uses zero flag if rd==7)
                    end
                    4'ha: begin  // JNZ rd, absolute
                    end
                    4'hb: begin  // PUSH engine-to-host FIFO
                        if (!tx_full) begin
                            tx_fifo[tx_wr] <= regs[rs][7:0];
                            tx_wr <= tx_wr + 4'd1;
                        end
                    end
                    4'hc: begin  // POP host-to-engine FIFO
                        if (!rx_empty) begin
                            regs[rd] <= {8'd0, rx_fifo[rx_rd]};
                            rx_rd <= rx_rd + 4'd1;
                            zero <= (rx_fifo[rx_rd] == 0);
                        end
                    end
                    4'hd: begin  // IN pins
                        regs[rd] <= {8'd0, pins_in};
                        zero <= (pins_in == 0);
                    end
                    4'he: begin  // EVENT flags: bit8 set, low byte mask
                        if (instr[8]) event_value <= event_value | {8'd0, instr[7:0]};
                        else event_value <= event_value & ~{8'd0, instr[7:0]};
                    end
                    default: begin  // SYSTEM; subop 0 halts, others nop
                        if (instr[3:0] == 4'h0) active <= 1'b0;
                    end
                endcase
                pc <= pc_next;
            end
        end
    end

    wire _unused = &{ENGINE_ID, event_in, 1'b0};
endmodule
