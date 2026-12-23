`timescale 1ns/1ps
`default_nettype none
module tb_top;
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
    task spi_byte(input [7:0] b);
        integer i;
        begin
            for (i=7;i>=0;i=i-1) spi_bit(b[i]);
        end
    endtask
    task spi_select; begin ui_in[2]=0; repeat(4) @(posedge clk); end endtask
    task spi_deselect; begin ui_in[0]=0; ui_in[2]=1; repeat(8) @(posedge clk); end endtask

    integer rises;
    always @(posedge uio_out[0]) rises = rises + 1;

    integer i;
    initial begin
        rises=0;
        repeat(5) @(posedge clk); rst_n=1; repeat(5) @(posedge clk);
        // Program engine 0 with the blink image at consecutive addresses.
        spi_select(); spi_byte(8'h10); spi_byte(8'h00);
        spi_byte(8'h40); spi_byte(8'h01); // oe 1
        spi_byte(8'h11); spi_byte(8'h08); // ldi r1,8
        spi_byte(8'h30); spi_byte(8'h01); // out 1
        spi_byte(8'h00); spi_byte(8'h07); // delay 7
        spi_byte(8'h30); spi_byte(8'h00); // out 0
        spi_byte(8'h00); spi_byte(8'h07); // delay 7
        spi_byte(8'h12); spi_byte(8'h01); // ldi r2,1
        spi_byte(8'h21); spi_byte(8'h22); // alu r1,r2,sub
        spi_byte(8'ha1); spi_byte(8'h02); // jnz r1,2
        spi_byte(8'hf0); spi_byte(8'h00); // halt
        spi_deselect();
        $display("MARK_LOADED t=%0t", $time);

        // Run engine 0: CSR write control=1.
        spi_select(); spi_byte(8'h01); spi_byte(8'h00); spi_byte(8'h01); spi_deselect();
        $display("MARK_RUNSTART t=%0t", $time);
        repeat(1000) @(posedge clk);
        $display("MARK_RUNEND t=%0t", $time);
        $display("TOPFINISH uio_out=%02x uio_oe=%02x uo=%02x pc0=%02x", uio_out, uio_oe, uo_out, dut.pc0);
        if (uio_oe[0] !== 1'b1) begin $display("FAIL oe"); $fatal; end
        if (rises != 8) begin $display("FAIL rises=%0d", rises); $fatal; end
        $display("PASS top smoke");
        $finish;
    end
endmodule
