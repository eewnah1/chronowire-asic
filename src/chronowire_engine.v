/*
 * Chronowire deterministic pin-timing engine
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

    reg [15:0] progmem [0:255];
    reg [15:0] regs [0:7];
    reg [7:0] pc;
    reg active;
    reg run_d;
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

    wire [15:0] instr = progmem[pc];
    wire [3:0] opcode = instr[15:12];
    wire [2:0] rd = instr[10:8];
    wire [2:0] rs = instr[6:4];
    wire [3:0] alu_fn = instr[3:0];
    wire [7:0] imm8 = instr[7:0];
    wire [11:0] imm12 = instr[11:0];

    wire rx_empty = (rx_count == 0);
    wire tx_full = (tx_count == 16);
    wire engine_execute = run && run_d && active && (delay_count == 0);
    wire do_tx_push = engine_execute && (opcode == 4'hb) && !tx_full;
    wire do_rx_pop = engine_execute && (opcode == 4'hc) && !rx_empty;

    reg [15:0] alu_result;
    reg event_write;
    reg [15:0] event_value;

    assign event_out = event_value;

    integer i;
    always @(posedge clk) begin
        if (!rst_n) begin
            pc <= 8'd0;
            active <= 1'b0;
            zero <= 1'b0;
            delay_count <= 12'd0;
            pins_out <= 8'd0;
            pins_oe <= 8'd0;
            rx_wr <= 4'd0; rx_rd <= 4'd0; rx_count <= 5'd0;
            tx_wr <= 4'd0; tx_rd <= 4'd0; tx_count <= 5'd0;
            event_value <= 16'd0;
            for (i = 0; i < 8; i = i + 1) regs[i] <= 16'd0;
        end else begin
            if (prog_we) begin
                progmem[prog_addr] <= prog_data;
            end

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
                pc <= 8'd0;
                delay_count <= 12'd0;
            end else if (!run_d) begin
                run_d <= 1'b1;
                active <= 1'b1;
                pc <= 8'd0;
                delay_count <= 12'd0;
            end else if (!active) begin
                // halted until the host drops and raises run
            end else if (delay_count != 0) begin
                delay_count <= delay_count - 12'd1;
            end else begin
                case (opcode)
                    4'h0: begin  // DELAY imm12+1 total cycles
                        delay_count <= imm12;
                        pc <= pc + 8'd1;
                    end
                    4'h1: begin  // LDI rd, imm8
                        regs[rd] <= {8'd0, imm8};
                        zero <= (imm8 == 0);
                        pc <= pc + 8'd1;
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
                        pc <= pc + 8'd1;
                    end
                    4'h3: begin  // OUT immediate
                        pins_out <= imm8;
                        pc <= pc + 8'd1;
                    end
                    4'h4: begin  // OE immediate
                        pins_oe <= imm8;
                        pc <= pc + 8'd1;
                    end
                    4'h5: begin  // OUT register low byte
                        pins_out <= regs[rs][7:0];
                        pc <= pc + 8'd1;
                    end
                    4'h6: begin  // OE register low byte
                        pins_oe <= regs[rs][7:0];
                        pc <= pc + 8'd1;
                    end
                    4'h7: begin  // WAIT pin[index] == level
                        if (pins_in[rd] == instr[0]) pc <= pc + 8'd1;
                    end
                    4'h8: begin  // JMP absolute
                        pc <= imm8;
                    end
                    4'h9: begin  // JZ rd, absolute (uses zero flag if rd==7, otherwise regs[rd]==0)
                        if ((rd == 3'd7) ? zero : (regs[rd] == 0)) pc <= imm8;
                        else pc <= pc + 8'd1;
                    end
                    4'ha: begin  // JNZ rd, absolute
                        if (!((rd == 3'd7) ? zero : (regs[rd] == 0))) pc <= imm8;
                        else pc <= pc + 8'd1;
                    end
                    4'hb: begin  // PUSH engine-to-host FIFO
                        if (!tx_full) begin
                            tx_fifo[tx_wr] <= regs[rs][7:0];
                            tx_wr <= tx_wr + 4'd1;
                            pc <= pc + 8'd1;
                        end
                    end
                    4'hc: begin  // POP host-to-engine FIFO
                        if (!rx_empty) begin
                            regs[rd] <= {8'd0, rx_fifo[rx_rd]};
                            rx_rd <= rx_rd + 4'd1;
                            zero <= (rx_fifo[rx_rd] == 0);
                            pc <= pc + 8'd1;
                        end
                    end
                    4'hd: begin  // IN pins
                        regs[rd] <= {8'd0, pins_in};
                        zero <= (pins_in == 0);
                        pc <= pc + 8'd1;
                    end
                    4'he: begin  // EVENT flags: bit8 set, low byte mask, high byte value extension
                        if (instr[8]) event_value <= event_value | {8'd0, instr[7:0]};
                        else event_value <= event_value & ~{8'd0, instr[7:0]};
                        pc <= pc + 8'd1;
                    end
                    default: begin  // SYSTEM; subop 0 halts, others nop
                        if (instr[3:0] == 4'h0) active <= 1'b0;
                        pc <= pc + 8'd1;
                    end
                endcase
            end
        end
    end

    wire _unused = &{ENGINE_ID, event_in, 1'b0};
endmodule
