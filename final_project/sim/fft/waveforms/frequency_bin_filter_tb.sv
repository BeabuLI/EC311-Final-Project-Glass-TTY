`timescale 1ns/1ps
module frequency_bin_filter_tb;
    reg clk = 0, rst = 1;
    reg [1:0] filter_select = 0;
    reg signed [31:0] input_real = 0, input_imag = 0;
    wire [63:0] bin_in = {input_imag, input_real};
    reg in_valid = 0, in_last = 0, out_ready = 1;
    wire in_ready, out_valid, out_last;
    wire [63:0] bin_out, original_bin_out;
    wire signed [25:0] output_real = bin_out[25:0];
    wire signed [25:0] output_imag = bin_out[57:32];
    wire signed [25:0] original_real = original_bin_out[25:0];
    wire signed [25:0] original_imag = original_bin_out[57:32];
    reg [2:0] phase = 0;
    integer output_count = 0;
    reg signed [25:0] rotated_real = 0, rotated_imag = 0;
    reg done = 0;
    always #5 clk = ~clk;
    // These simulation-only banks are H0=1 and H1=j for simple arithmetic.
    frequency_bin_filter #(.BANK0_FILE("demo_unity.mem"),
                          .BANK1_FILE("demo_rotate.mem")) dut (.*);
    always @(posedge clk) if (out_valid && out_ready) begin
        output_count <= output_count + 1;
        if (output_count == 2) begin
            rotated_real <= output_real;
            rotated_imag <= output_imag;
        end
    end

    initial begin
        #20 rst = 0; phase = 1;
        input_real = 1000; input_imag = 200; in_valid = 1;
        #10 filter_select = 1; input_real = -1000; input_imag = -200; in_last = 1;
        // Switching mid-frame keeps H0: outputs 1000+j200, then -1000-j200.
        #10 in_valid = 0; in_last = 0;
        #50 phase = 2;
        input_real = 1000; input_imag = 200; in_valid = 1;
        // New frame selects H1: j*(1000+j200) = -200+j1000.
        #10 input_real = 0; input_imag = -33554432; in_last = 1;
        // Negating the minimum 26-bit imaginary value saturates to +33554431.
        #10 in_valid = 0; in_last = 0; out_ready = 0; phase = 3;
        #80 out_ready = 1; phase = 4; // Output and original sideband held during stall.
        #50 done = 1;
        $display("DONE frequency_bin_filter_tb: outputs=%0d rotated=%0d+j%0d",
                 output_count, rotated_real, rotated_imag);
        $finish;
    end
endmodule
