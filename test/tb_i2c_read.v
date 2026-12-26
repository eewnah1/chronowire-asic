`timescale 1ns/1ps
`default_nettype none
module tb_i2c_read;
    reg clk=0, rst_n=0, run=0;
    reg [7:0] pins_in;
    wire [7:0] pins_out, pins_oe;
    reg slave_sda_drive;
    integer bit_count;
    integer byte_index;
    integer tx_bit_count;
    integer slave_state;
    integer start_count;
    integer stop_count;
    integer ack_sent_count;
    reg [7:0] shift;
    reg [7:0] rx_bytes [0:2];
    reg [7:0] tx_shift;
    reg master_nack;
    wire controller_sda_low = pins_oe[4] && (pins_out[4] == 1'b0);
    wire controller_scl_low = pins_oe[5] && (pins_out[5] == 1'b0);
    wire sda_line = (controller_sda_low || slave_sda_drive) ? 1'b0 : 1'b1;
    wire scl_line = controller_scl_low ? 1'b0 : 1'b1;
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

    always @* begin
        pins_in = 8'hff;
        pins_in[4] = sda_line;
        pins_in[5] = scl_line;
    end

    // START and repeated START both reset bit framing. Byte index is not
    // reset: the programmed transaction deliberately uses repeated START
    // after the register-address byte.
    always @(negedge sda_line) begin
        if (scl_line) begin
            start_count = start_count + 1;
            bit_count = 0;
            shift = 0;
        end
    end

    always @(posedge sda_line) begin
        if (scl_line) stop_count = stop_count + 1;
    end

    // Capture master-transmitted bits on rising SCL. The eighth bit moves the
    // target into its ACK phase; the ninth clock is deliberately not data.
    always @(posedge scl_line) begin
        if (slave_state == 0) begin
            if (bit_count < 8) begin
                if (bit_count == 7) begin
                    rx_bytes[byte_index] = {shift[6:0], sda_line};
                    shift = {shift[6:0], sda_line};
                    bit_count = 8;
                end else begin
                    shift = {shift[6:0], sda_line};
                    bit_count = bit_count + 1;
                end
            end
        end else if (slave_state == 2) begin
            master_nack = sda_line;
            slave_state = 3;
        end
    end

    // Drive ACK after each of the three write-phase bytes. After the read
    // address is acknowledged, transmit one independent data byte MSB first.
    always @(negedge scl_line) begin
        if (slave_state == 0) begin
            if (bit_count == 8) begin
                slave_sda_drive = 1'b1;
                ack_sent_count = ack_sent_count + 1;
                bit_count = 9;
            end else if (bit_count == 9) begin
                slave_sda_drive = 1'b0;
                bit_count = 0;
                shift = 0;
                if (byte_index == 2) begin
                    slave_state = 1;
                    tx_shift = 8'ha6;
                    slave_sda_drive = (tx_shift[7] == 1'b0);
                    tx_shift = {tx_shift[6:0], 1'b0};
                    tx_bit_count = 1;
                end
                byte_index = byte_index + 1;
            end
        end else if (slave_state == 1) begin
            if (tx_bit_count < 8) begin
                slave_sda_drive = (tx_shift[7] == 1'b0);
                tx_shift = {tx_shift[6:0], 1'b0};
                tx_bit_count = tx_bit_count + 1;
            end else begin
                slave_sda_drive = 1'b0;
                slave_state = 2;
            end
        end
    end

    initial begin
        slave_sda_drive=0; bit_count=0; byte_index=0; tx_bit_count=0;
        slave_state=0; start_count=0; stop_count=0; ack_sent_count=0;
        shift=0; tx_shift=0; master_nack=0;
        rx_bytes[0]=0; rx_bytes[1]=0; rx_bytes[2]=0;
        $readmemh("i2c_read.hex", image);
        repeat(4) @(posedge clk); rst_n=1;
        repeat(2) @(posedge clk); load_image(140);
        @(negedge clk);
        dut.rx_fifo[0] = 8'ha4;   // device write address
        dut.rx_fifo[1] = 8'h0d;   // register address
        dut.rx_fifo[2] = 8'ha5;   // device read address
        dut.rx_count = 3;
        run=1;
        repeat(5000) @(posedge clk);
        $display("I2CRD bytes=%02x %02x %02x starts=%0d stops=%0d acks=%0d nack=%b data=%02x status=%02x event=%02x txc=%0d",
                 rx_bytes[0], rx_bytes[1], rx_bytes[2], start_count, stop_count, ack_sent_count,
                 master_nack, dut.tx_fifo[0], dut.tx_fifo[1], dut.event_out, dut.tx_count);
        if (rx_bytes[0] !== 8'ha4 || rx_bytes[1] !== 8'h0d || rx_bytes[2] !== 8'ha5) begin $display("FAIL I2C write/restart bytes"); $fatal; end
        if (start_count != 2) begin $display("FAIL missing repeated START"); $fatal; end
        if (stop_count < 1) begin $display("FAIL missing STOP"); $fatal; end
        if (ack_sent_count != 3 || dut.tx_count < 2 || dut.tx_fifo[1] !== 8'h03) begin $display("FAIL I2C read ACK status"); $fatal; end
        if (dut.tx_fifo[0] !== 8'ha6) begin $display("FAIL I2C read data"); $fatal; end
        if (!master_nack) begin $display("FAIL missing final NACK"); $fatal; end
        if (dut.event_out[2] !== 1'b1) begin $display("FAIL completion event"); $fatal; end
        $display("PASS i2c repeated-start read");
        $finish;
    end
endmodule
