`timescale 1ns/1ps
`default_nettype none
module tb_capture_host;
    reg clk=0, rst_n=0;
    reg [7:0] ui_in=8'h04; // CS high
    wire [7:0] uo_out;
    reg [7:0] uio_in=8'hff;
    wire [7:0] uio_out, uio_oe;
    always #10 clk=~clk;

    tt_um_chronowire dut(
        .ui_in(ui_in), .uo_out(uo_out), .uio_in(uio_in),
        .uio_out(uio_out), .uio_oe(uio_oe), .ena(1'b1), .clk(clk), .rst_n(rst_n)
    );

    task spi_bit(input bit b);
        begin
            ui_in[1]=b; ui_in[0]=0; repeat(4) @(posedge clk);
            ui_in[0]=1; repeat(4) @(posedge clk);
        end
    endtask
    task spi_bit_io(input bit b, output bit r);
        begin
            ui_in[1]=b; ui_in[0]=0;
            repeat(3) @(posedge clk);
            r = uo_out[0];
            repeat(1) @(posedge clk);
            ui_in[0]=1; repeat(4) @(posedge clk);
        end
    endtask
    task spi_byte(input [7:0] b);
        integer i;
        begin
            for (i=7;i>=0;i=i-1) spi_bit(b[i]);
        end
    endtask
    task spi_xfer(input [7:0] b, output [7:0] r);
        integer i;
        bit rb;
        begin
            r = 8'h00;
            for (i=7;i>=0;i=i-1) begin
                spi_bit_io(b[i], rb);
                r = {r[6:0], rb};
            end
        end
    endtask
    task spi_select; begin ui_in[2]=0; repeat(4) @(posedge clk); end endtask
    task spi_deselect; begin ui_in[0]=0; ui_in[2]=1; repeat(8) @(posedge clk); end endtask

    task csr_write(input [7:0] addr, input [7:0] value);
        begin
            spi_select(); spi_byte(8'h01); spi_byte(addr); spi_byte(value); spi_deselect();
        end
    endtask
    task csr_read(input [7:0] addr, output [7:0] value);
        reg [7:0] ignored;
        begin
            spi_select(); spi_byte(8'h02); spi_byte(addr); spi_xfer(8'h00, value); spi_deselect();
        end
    endtask

    reg [7:0] value;
    reg [7:0] b0,b1,b2,b3;
    reg [31:0] record0;
    initial begin
        repeat(5) @(posedge clk); rst_n=1; repeat(5) @(posedge clk);

        // Enable capture, then produce a falling and rising edge on pin 0.
        csr_write(8'h00, 8'h10);
        repeat(20) @(posedge clk);
        @(negedge clk); uio_in[0]=0;
        repeat(30) @(posedge clk);
        @(negedge clk); uio_in[0]=1;
        repeat(30) @(posedge clk);
        csr_write(8'h00, 8'h00);

        // Control CSR readback validates the host read path.
        csr_write(8'h00, 8'h10);
        csr_read(8'h00, value);
        $display("CSR00 read=%02x", value);
        if (value !== 8'h10) begin $display("FAIL host CSR readback"); $fatal; end
        csr_write(8'h00, 8'h00);

        // Read trace record 0 one byte lane at a time through host CSRs.
        csr_write(8'h0c, 8'h00);
        csr_write(8'h0d, 8'h00); csr_read(8'h0e, b0);
        csr_write(8'h0d, 8'h01); csr_read(8'h0e, b1);
        csr_write(8'h0d, 8'h02); csr_read(8'h0e, b2);
        csr_write(8'h0d, 8'h03); csr_read(8'h0e, b3);
        record0 = {b3,b2,b1,b0};
        csr_read(8'h0f, value);
        $display("TRACE rec0=%08x count=%02x wrptr=%02x", record0, value, dut.capture.wr_ptr);
        if (value !== 8'h02) begin $display("FAIL capture count"); $fatal; end
        if (record0[2:0] !== 3'd0 || record0[3] !== 1'b0) begin $display("FAIL first edge identity"); $fatal; end
        if (record0[31:4] == 28'd0) begin $display("FAIL zero timestamp"); $fatal; end
        $display("PASS capture host readout");
        $finish;
    end
endmodule
