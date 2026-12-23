`timescale 1ns/1ps
`default_nettype none
module tb_capture_uart;
    reg clk=0, rst_n=0;
    reg [7:0] ui_in=8'h04;
    wire [7:0] uo_out;
    wire [7:0] uio_in;
    wire [7:0] uio_out, uio_oe;
    reg [15:0] image [0:255];
    integer i;
    integer fd;
    always #10 clk=~clk;

    wire loop0 = uio_oe[0] ? uio_out[0] : 1'b1;
    assign uio_in = {7'b1111111, loop0};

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
        integer j;
        begin
            for (j=7;j>=0;j=j-1) spi_bit(b[j]);
        end
    endtask
    task spi_xfer(input [7:0] b, output [7:0] r);
        integer j;
        bit rb;
        begin
            r = 8'h00;
            for (j=7;j>=0;j=j-1) begin
                spi_bit_io(b[j], rb);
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
        begin
            spi_select(); spi_byte(8'h02); spi_byte(addr); spi_xfer(8'h00, value); spi_deselect();
        end
    endtask
    task fifo_write0(input [7:0] value);
        begin
            spi_select(); spi_byte(8'h20); spi_byte(8'h00); spi_byte(value); spi_deselect();
        end
    endtask
    task program_engine0;
        integer j;
        begin
            spi_select(); spi_byte(8'h10); spi_byte(8'h00);
            for (j=0;j<24;j=j+1) begin
                spi_byte(image[j][15:8]); spi_byte(image[j][7:0]);
            end
            spi_deselect();
        end
    endtask

    reg [7:0] count;
    reg [7:0] lane;
    reg [7:0] b0,b1,b2,b3;
    reg [31:0] record_word;
    initial begin
        for (i=0;i<256;i=i+1) image[i]=16'hf000;
        $readmemh("uart_tx.hex", image);
        repeat(5) @(posedge clk); rst_n=1; repeat(5) @(posedge clk);
        program_engine0();
        fifo_write0(8'h5a);

        // Pin ownership defaults to engine zero. Run engine zero and capture
        // the looped-back UART wire concurrently.
        csr_write(8'h00, 8'h11);
        repeat(520) @(posedge clk);
        csr_write(8'h00, 8'h00);

        csr_read(8'h0f, count);
        $display("CAPTURE count=%02x wrptr=%02x", count, dut.capture.wr_ptr);
        if (count < 4) begin $display("FAIL too few UART capture edges"); $fatal; end
        fd = $fopen("output/capture_uart_trace.hex", "w");
        for (i=0; i<count && i<16; i=i+1) begin
            csr_write(8'h0c, i[7:0]);
            csr_write(8'h0d, 8'h00); csr_read(8'h0e, b0);
            csr_write(8'h0d, 8'h01); csr_read(8'h0e, b1);
            csr_write(8'h0d, 8'h02); csr_read(8'h0e, b2);
            csr_write(8'h0d, 8'h03); csr_read(8'h0e, b3);
            record_word = {b3,b2,b1,b0};
            $fwrite(fd, "%08x\n", record_word);
            $display("TRACE %0d %08x", i, record_word);
        end
        $fclose(fd);
        $display("PASS capture uart trace");
        $finish;
    end
endmodule
