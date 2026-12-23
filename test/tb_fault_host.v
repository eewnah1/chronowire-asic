`timescale 1ns/1ps
`default_nettype none
module tb_fault_host;
    reg clk=0, rst_n=0;
    reg [7:0] ui_in=8'h04;
    wire [7:0] uo_out;
    wire [7:0] uio_out, uio_oe;
    wire [7:0] pad_in;
    always #10 clk=~clk;

    genvar gp;
    generate
        for (gp=0; gp<8; gp=gp+1) begin : padmodel
            assign pad_in[gp] = uio_oe[gp] ? uio_out[gp] : 1'b1;
        end
    endgenerate

    tt_um_chronowire dut(
        .ui_in(ui_in), .uo_out(uo_out), .uio_in(pad_in),
        .uio_out(uio_out), .uio_oe(uio_oe), .ena(1'b1), .clk(clk), .rst_n(rst_n)
    );

    task spi_bit(input bit b);
        begin
            ui_in[1]=b; ui_in[0]=0; repeat(4) @(posedge clk);
            ui_in[0]=1; repeat(4) @(posedge clk);
        end
    endtask
    task spi_byte(input [7:0] b);
        integer i;
        begin
            for (i=7;i>=0;i=i-1) spi_bit(b[i]);
        end
    endtask
    task spi_select; begin ui_in[2]=0; repeat(4) @(posedge clk); end endtask
    task spi_deselect; begin ui_in[0]=0; ui_in[2]=1; repeat(8) @(posedge clk); end endtask
    task csr_write(input [7:0] addr, input [7:0] value);
        begin
            spi_select(); spi_byte(8'h01); spi_byte(addr); spi_byte(value); spi_deselect();
        end
    endtask

    integer active_cycles;
    initial begin
        repeat(5) @(posedge clk); rst_n=1; repeat(5) @(posedge clk);
        // Program engine 0 with the blink image.
        spi_select(); spi_byte(8'h10); spi_byte(8'h00);
        spi_byte(8'h40); spi_byte(8'h01);
        spi_byte(8'h11); spi_byte(8'h08);
        spi_byte(8'h30); spi_byte(8'h01);
        spi_byte(8'h00); spi_byte(8'h07);
        spi_byte(8'h30); spi_byte(8'h00);
        spi_byte(8'h00); spi_byte(8'h07);
        spi_byte(8'h12); spi_byte(8'h01);
        spi_byte(8'h21); spi_byte(8'h22);
        spi_byte(8'ha1); spi_byte(8'h02);
        spi_byte(8'hf0); spi_byte(8'h00);
        spi_deselect();

        // Trigger once on a rising edge of pin0 and invert that wire for 8 core clocks.
        csr_write(8'h08, 8'h01); // trigger mask
        csr_write(8'h09, 8'h01); // rising edge
        csr_write(8'h0a, 8'h01); // fault mask
        csr_write(8'h0b, 8'h08); // fault length
        csr_write(8'h00, 8'h31); // engine0 + capture + fault enable

        wait(dut.capture.triggered === 1'b1);
        @(posedge clk);
        if (!dut.capture.fault_active) begin $display("FAIL fault did not activate"); $fatal; end
        if (uio_oe[0] !== 1'b1 || dut.out0[0] !== 1'b1 || uio_out[0] !== 1'b0) begin
            $display("FAIL inversion out0=%b wire=%b oe=%b", dut.out0[0], uio_out[0], uio_oe[0]); $fatal;
        end
        active_cycles=0;
        while (dut.capture.fault_active && active_cycles < 30) begin
            @(posedge clk); active_cycles=active_cycles+1;
        end
        $display("FAULT active_cycles=%0d triggered=%b uo=%02x", active_cycles, dut.capture.triggered, uo_out);
        if (active_cycles < 5 || active_cycles > 12) begin $display("FAIL fault pulse length"); $fatal; end
        if (!dut.capture.triggered || uo_out[3] !== 1'b1) begin $display("FAIL trigger status"); $fatal; end
        $display("PASS trigger controlled fault injection");
        $finish;
    end
endmodule
