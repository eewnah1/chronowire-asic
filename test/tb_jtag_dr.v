`timescale 1ns/1ps
`default_nettype none
module tb_jtag_dr;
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

    localparam ST_TLR=0, ST_RTI=1, ST_SELDR=2, ST_CAPDR=3, ST_SHIFTDR=4,
               ST_EXIT1DR=5, ST_PAUSEDR=6, ST_EXIT2DR=7, ST_UPDATEDR=8,
               ST_SELIR=9, ST_CAPIR=10, ST_SHIFTIR=11, ST_EXIT1IR=12,
               ST_PAUSEIR=13, ST_EXIT2IR=14, ST_UPDATEIR=15;
    reg [3:0] tap_state;
    reg [7:0] dr_response;
    reg [7:0] tdo_shift;
    reg [7:0] tdi_shift;
    integer tdi_bits;
    integer shift_entries;
    integer reset_seen;
    reg shift_data_clocked;

    wire tdi = pins_out[0];
    wire tck = pins_out[2];
    wire tms = pins_out[3];

    // Independent JTAG TAP state machine. The model checks the standard
    // state transitions and captures TDI only while in Shift-DR.
    always @(posedge tck) begin
        case (tap_state)
            ST_TLR:      tap_state <= tms ? ST_TLR : ST_RTI;
            ST_RTI:      tap_state <= tms ? ST_SELDR : ST_RTI;
            ST_SELDR:    tap_state <= tms ? ST_SELIR : ST_CAPDR;
            ST_CAPDR:    tap_state <= tms ? ST_EXIT1DR : ST_SHIFTDR;
            ST_SHIFTDR:  tap_state <= tms ? ST_EXIT1DR : ST_SHIFTDR;
            ST_EXIT1DR:  tap_state <= tms ? ST_UPDATEDR : ST_PAUSEDR;
            ST_PAUSEDR:  tap_state <= tms ? ST_EXIT2DR : ST_PAUSEDR;
            ST_EXIT2DR:  tap_state <= tms ? ST_UPDATEDR : ST_SHIFTDR;
            ST_UPDATEDR: tap_state <= tms ? ST_SELDR : ST_RTI;
            ST_SELIR:    tap_state <= tms ? ST_TLR : ST_CAPIR;
            ST_CAPIR:    tap_state <= tms ? ST_EXIT1IR : ST_SHIFTIR;
            ST_SHIFTIR:  tap_state <= tms ? ST_EXIT1IR : ST_SHIFTIR;
            ST_EXIT1IR:  tap_state <= tms ? ST_UPDATEIR : ST_PAUSEIR;
            ST_PAUSEIR:  tap_state <= tms ? ST_EXIT2IR : ST_PAUSEIR;
            ST_EXIT2IR:  tap_state <= tms ? ST_UPDATEIR : ST_SHIFTIR;
            default:     tap_state <= tms ? ST_SELIR : ST_RTI;
        endcase
        if (tap_state == ST_TLR && !tms) reset_seen = reset_seen + 1;
        if (tap_state == ST_SELDR && !tms) begin
            tdo_shift = dr_response;
            tdi_shift = 8'h00;
            tdi_bits = 0;
        end
        if (tap_state == ST_SHIFTDR) begin
            tdi_shift = {tdi_shift[6:0], tdi};
            tdi_bits = tdi_bits + 1;
            shift_data_clocked = 1'b1;
        end
        if (tap_state == ST_CAPDR && !tms) shift_entries = shift_entries + 1;
    end

    // A real TAP updates TDO on the falling clock edge. Outside shift states
    // this model drives TDO high; in shift states it presents the moving MSB.
    always @(negedge tck) begin
        if (tap_state == ST_SHIFTDR && shift_data_clocked) begin
            tdo_shift = {tdo_shift[6:0], 1'b0};
            shift_data_clocked = 1'b0;
        end
    end
    always @* begin
        pins_in = 8'hff;
        if (tap_state == ST_SHIFTDR || tap_state == ST_CAPDR) pins_in[1] = tdo_shift[7];
    end

    initial begin
        tap_state = ST_TLR;
        dr_response = 8'h3c;
        tdo_shift = 8'h00;
        tdi_shift = 8'h00;
        tdi_bits = 0;
        shift_entries = 0;
        reset_seen = 0;
        shift_data_clocked = 0;
        $readmemh("jtag_dr.hex", image);
        repeat(4) @(posedge clk); rst_n=1;
        repeat(2) @(posedge clk); load_image(180);
        @(negedge clk);
        dut.rx_fifo[0] = 8'ha5;
        dut.rx_count = 1;
        run=1;
        repeat(1300) @(posedge clk);
        $display("JTAG state=%0d rx=%02x tdi=%02x bits=%0d entries=%0d count=%0d", tap_state, dut.tx_fifo[0], tdi_shift, tdi_bits, shift_entries, dut.tx_count);
        if (dut.tx_count < 1) begin $display("FAIL missing JTAG response"); $fatal; end
        if (dut.tx_fifo[0] !== 8'h3c) begin $display("FAIL JTAG TDO capture"); $fatal; end
        if (tdi_shift !== 8'ha5 || tdi_bits != 8) begin $display("FAIL JTAG TDI shift"); $fatal; end
        if (shift_entries != 1 || tap_state != ST_RTI) begin $display("FAIL JTAG TAP navigation"); $fatal; end
        $display("PASS jtag shift-dr navigation");
        $finish;
    end
endmodule
