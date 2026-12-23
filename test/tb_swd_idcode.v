`timescale 1ns/1ps
`default_nettype none
module tb_swd_idcode;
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

    wire swdio = pins_oe[0] ? pins_out[0] : pins_in[0];
    wire swclk = pins_out[1];

    localparam S_RESET1=0, S_SELECT=1, S_RESET2=2, S_REQUEST=3,
               S_TURN=4, S_ACK=5, S_DATA=6, S_PARITY=7, S_DONE=8;
    reg [3:0] state;
    integer reset_count;
    integer bit_count;
    reg [15:0] select_value;
    reg [7:0] request_value;
    reg [31:0] idcode;
    reg [2:0] ack_value;
    reg data_parity;
    integer select_seen;
    integer request_seen;

    // Independent SWD target. It requires both line resets, the 0x79e7
    // select sequence, and the exact IDCODE read request before replying.
    always @(posedge swclk) begin
        case (state)
            S_RESET1, S_RESET2: begin
                if (swdio) begin
                    reset_count = reset_count + 1;
                    if (reset_count == 50) begin
                        state <= (state == S_RESET1) ? S_SELECT : S_REQUEST;
                        reset_count = 0;
                        bit_count = 0;
                        select_value = 0;
                        request_value = 0;
                    end
                end else begin
                    reset_count = 0;
                end
            end
            S_SELECT: begin
                if (swdio) select_value = select_value | (16'h0001 << bit_count);
                if (bit_count == 15) begin
                    if (select_value == 16'h79e7) begin
                        select_seen = select_seen + 1;
                        state <= S_RESET2;
                    end else begin
                        state <= S_RESET1;
                    end
                    bit_count = 0;
                    reset_count = 0;
                end else bit_count = bit_count + 1;
            end
            S_REQUEST: begin
                if (swdio) request_value = request_value | (8'h01 << bit_count);
                if (bit_count == 7) begin
                    if (request_value == 8'ha5) begin
                        request_seen = request_seen + 1;
                        state <= S_TURN;
                    end else begin
                        state <= S_RESET1;
                    end
                    bit_count = 0;
                end else bit_count = bit_count + 1;
            end
            S_TURN: begin
                state <= S_ACK;
                bit_count = 0;
            end
            S_ACK: begin
                if (bit_count == 2) begin
                    state <= S_DATA;
                    bit_count = 0;
                end else bit_count = bit_count + 1;
            end
            S_DATA: begin
                if (bit_count == 31) begin
                    state <= S_PARITY;
                    bit_count = 0;
                end else bit_count = bit_count + 1;
            end
            S_PARITY: begin
                state <= S_DONE;
            end
            default: state <= S_DONE;
        endcase
    end

    // Target-side SWDIO driver. ACK OK is 001 binary, sent LSB first as 1,0,0.
    // The chosen IDCODE is a test value with even wire parity.
    always @* begin
        pins_in = 8'hff;
        if (state == S_ACK) begin
            pins_in[0] = (bit_count == 0);
        end else if (state == S_DATA) begin
            pins_in[0] = idcode[bit_count];
        end else if (state == S_PARITY) begin
            pins_in[0] = data_parity;
        end
    end

    initial begin
        state = S_RESET1;
        reset_count = 0;
        bit_count = 0;
        select_value = 0;
        request_value = 0;
        idcode = 32'h1ba00477;
        data_parity = ^32'h1ba00477;
        select_seen = 0;
        request_seen = 0;
        $readmemh("swd_idcode.hex", image);
        repeat(4) @(posedge clk); rst_n=1;
        repeat(2) @(posedge clk); load_image(240);
        @(negedge clk);
        run=1;
        repeat(3600) @(posedge clk);
        $display("SWD state=%0d select=%0d request=%0d bytes=%02x %02x %02x %02x count=%0d event=%04x",
            state, select_seen, request_seen, dut.tx_fifo[0], dut.tx_fifo[1], dut.tx_fifo[2], dut.tx_fifo[3], dut.tx_count, dut.event_out);
        if (select_seen != 1 || request_seen != 1) begin $display("FAIL SWD reset/select/request"); $fatal; end
        if (state != S_DONE) begin $display("FAIL SWD transaction incomplete"); $fatal; end
        if (dut.tx_count < 4) begin $display("FAIL missing SWD data bytes"); $fatal; end
        if (dut.tx_fifo[0] !== 8'h77 || dut.tx_fifo[1] !== 8'h04 || dut.tx_fifo[2] !== 8'ha0 || dut.tx_fifo[3] !== 8'h1b) begin
            $display("FAIL SWD IDCODE capture"); $fatal;
        end
        if (dut.event_out[0] !== 1'b0) begin $display("FAIL SWD data parity"); $fatal; end
        $display("PASS swd idcode read");
        $finish;
    end
endmodule
