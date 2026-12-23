/*
 * Chronowire protocol-emulation ASIC top level for Tiny Tapeout
 * SPDX-License-Identifier: Apache-2.0
 */
`default_nettype none

module tt_um_chronowire (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);
    // Host SPI pins: ui[0]=SCLK, ui[1]=MOSI, ui[2]=CS_N, ui[3]=AUX trigger.
    wire host_sclk = ui_in[0];
    wire host_mosi = ui_in[1];
    wire host_csn  = ui_in[2];

    wire host_miso;
    wire host_irq;

    wire [3:0] engine_run;
    wire [7:0] pin_owner_lo, pin_owner_hi;
    wire capture_enable, fault_enable;
    wire [7:0] trigger_mask, trigger_edges, fault_mask, fault_clocks;
    wire [3:0] host_prog_we;
    wire [7:0] host_prog_addr;
    wire [15:0] host_prog_data;
    wire [3:0] host_rx_we;
    wire [7:0] host_rx_data;
    wire [3:0] host_tx_rd;
    wire [3:0] host_rx_full;
    wire [3:0] host_tx_empty;
    wire [7:0] host_tx_data0, host_tx_data1, host_tx_data2, host_tx_data3;
    wire [7:0] host_read_data;
    wire [7:0] trace_addr;
    wire [1:0] trace_lane;
    wire [7:0] trace_data;
    wire [7:0] trace_wr_ptr;

    chronowire_host host (
        .clk(clk), .rst_n(rst_n),
        .sclk(host_sclk), .mosi(host_mosi), .cs_n(host_csn), .miso(host_miso),
        .engine_run(engine_run),
        .pin_owner_lo(pin_owner_lo), .pin_owner_hi(pin_owner_hi),
        .capture_enable(capture_enable), .fault_enable(fault_enable),
        .trigger_mask(trigger_mask), .trigger_edges(trigger_edges),
        .fault_mask(fault_mask), .fault_clocks(fault_clocks),
        .prog_we(host_prog_we), .prog_addr(host_prog_addr), .prog_data(host_prog_data),
        .rx_we(host_rx_we), .rx_data(host_rx_data), .rx_full(host_rx_full),
        .tx_rd(host_tx_rd), .tx_empty(host_tx_empty),
        .tx_data0(host_tx_data0), .tx_data1(host_tx_data1),
        .tx_data2(host_tx_data2), .tx_data3(host_tx_data3),
        .read_data(host_read_data),
        .irq(host_irq),
        .status_in({capture_overflow, capture_triggered, host_tx_empty, 2'b00}),
        .trace_addr(trace_addr), .trace_lane(trace_lane), .trace_data(trace_data),
        .trace_wr_ptr(trace_wr_ptr), .capture_count(capture_count)
    );

    wire [7:0] out0, oe0, out1, oe1, out2, oe2, out3, oe3;
    wire [7:0] pc0, pc1, pc2, pc3;
    wire [15:0] ev0, ev1, ev2, ev3;
    wire [15:0] all_events = ev0 | ev1 | ev2 | ev3;

    chronowire_engine #(.ENGINE_ID(0)) eng0 (
        .clk(clk), .rst_n(rst_n), .run(engine_run[0]), .pins_in(uio_in),
        .pins_out(out0), .pins_oe(oe0),
        .prog_we(host_prog_we[0]), .prog_addr(host_prog_addr), .prog_data(host_prog_data),
        .host_rx_we(host_rx_we[0]), .host_rx_data(host_rx_data), .host_rx_full(host_rx_full[0]),
        .host_tx_rd(host_tx_rd[0]), .host_tx_data(host_tx_data0), .host_tx_empty(host_tx_empty[0]),
        .running(), .pc_out(pc0), .event_out(ev0), .event_in(all_events)
    );
    chronowire_engine #(.ENGINE_ID(1)) eng1 (
        .clk(clk), .rst_n(rst_n), .run(engine_run[1]), .pins_in(uio_in),
        .pins_out(out1), .pins_oe(oe1),
        .prog_we(host_prog_we[1]), .prog_addr(host_prog_addr), .prog_data(host_prog_data),
        .host_rx_we(host_rx_we[1]), .host_rx_data(host_rx_data), .host_rx_full(host_rx_full[1]),
        .host_tx_rd(host_tx_rd[1]), .host_tx_data(host_tx_data1), .host_tx_empty(host_tx_empty[1]),
        .running(), .pc_out(pc1), .event_out(ev1), .event_in(all_events)
    );
    chronowire_engine #(.ENGINE_ID(2)) eng2 (
        .clk(clk), .rst_n(rst_n), .run(engine_run[2]), .pins_in(uio_in),
        .pins_out(out2), .pins_oe(oe2),
        .prog_we(host_prog_we[2]), .prog_addr(host_prog_addr), .prog_data(host_prog_data),
        .host_rx_we(host_rx_we[2]), .host_rx_data(host_rx_data), .host_rx_full(host_rx_full[2]),
        .host_tx_rd(host_tx_rd[2]), .host_tx_data(host_tx_data2), .host_tx_empty(host_tx_empty[2]),
        .running(), .pc_out(pc2), .event_out(ev2), .event_in(all_events)
    );
    chronowire_engine #(.ENGINE_ID(3)) eng3 (
        .clk(clk), .rst_n(rst_n), .run(engine_run[3]), .pins_in(uio_in),
        .pins_out(out3), .pins_oe(oe3),
        .prog_we(host_prog_we[3]), .prog_addr(host_prog_addr), .prog_data(host_prog_data),
        .host_rx_we(host_rx_we[3]), .host_rx_data(host_rx_data), .host_rx_full(host_rx_full[3]),
        .host_tx_rd(host_tx_rd[3]), .host_tx_data(host_tx_data3), .host_tx_empty(host_tx_empty[3]),
        .running(), .pc_out(pc3), .event_out(ev3), .event_in(all_events)
    );

    wire [7:0] owner = {pin_owner_hi[7:6], pin_owner_hi[5:4], pin_owner_hi[3:2], pin_owner_hi[1:0],
                        pin_owner_lo[7:6], pin_owner_lo[5:4], pin_owner_lo[3:2], pin_owner_lo[1:0]};

    wire capture_triggered, capture_overflow, fault_active;
    wire [7:0] capture_count;
    chronowire_capture capture (
        .clk(clk), .rst_n(rst_n), .enable(capture_enable), .pins_in(uio_in),
        .trigger_mask(trigger_mask), .trigger_edges(trigger_edges),
        .fault_mask(fault_mask), .fault_clocks(fault_clocks), .fault_enable(fault_enable),
        .trace_addr(trace_addr), .trace_lane(trace_lane), .trace_data(trace_data),
        .trace_wr_ptr(trace_wr_ptr),
        .triggered(capture_triggered), .fault_active(fault_active), .overflow(capture_overflow),
        .capture_count(capture_count)
    );

    genvar p;
    generate
        for (p = 0; p < 8; p = p + 1) begin : pinmux
            wire [1:0] sel = (p < 4) ? pin_owner_lo[p*2 +: 2] : pin_owner_hi[(p-4)*2 +: 2];
            wire selected_out = (sel == 0) ? out0[p] : (sel == 1) ? out1[p] : (sel == 2) ? out2[p] : out3[p];
            wire selected_oe  = (sel == 0) ? oe0[p]  : (sel == 1) ? oe1[p]  : (sel == 2) ? oe2[p]  : oe3[p];
            assign uio_out[p] = selected_out ^ (fault_active & fault_mask[p]);
            assign uio_oe[p]  = selected_oe;
        end
    endgenerate

    assign uo_out = {capture_count[2:0], capture_overflow, capture_triggered, fault_active, host_irq, host_miso};

    wire _unused = &{ena, ui_in[7:4], pc0, pc1, pc2, pc3, host_read_data, owner, 1'b0};
endmodule
