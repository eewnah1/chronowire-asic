// Shared direct-engine program loader. The including testbench declares
// reg [15:0] image [0:255] and fills it with $readmemh before the task call.
task load_image;
    input integer words;
    integer load_index;
    begin
        prog_we = 1'b0;
        prog_addr = 8'd0;
        prog_data = 16'd0;
        @(negedge clk);
        for (load_index = 0; load_index < words; load_index = load_index + 1) begin
            prog_addr = load_index[7:0];
            prog_data = image[load_index];
            prog_we = 1'b1;
            @(negedge clk);
        end
        prog_we = 1'b0;
        prog_data = 16'd0;
    end
endtask
