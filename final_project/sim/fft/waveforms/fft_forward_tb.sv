`timescale 1ns/1ps
module fft_forward_tb;
    reg clk = 0, reset_n = 0, config_valid = 0;
    wire config_ready, input_ready, output_valid, output_last;
    reg input_valid = 0, input_last = 0, output_ready = 1;
    reg signed [15:0] input_sample = 0;
    wire [63:0] output_data;
    wire signed [25:0] fft_real = output_data[25:0];
    wire signed [25:0] fft_imag = output_data[57:32];
    wire unexpected_last, missing_last;
    reg [8:0] bin_index = 0;
    reg [2:0] phase = 0;
    integer n, frame, completed_frames = 0;
    reg signed [25:0] impulse_bin0 = 0, impulse_bin511 = 0, tone_bin32 = 0, tone_bin480 = 0;
    reg done = 0;
    always #5 clk = ~clk;
    fft_forward dut (
        .aclk(clk), .aresetn(reset_n),
        .s_axis_config_tdata(8'h01), .s_axis_config_tvalid(config_valid),
        .s_axis_config_tready(config_ready),
        .s_axis_data_tdata({16'b0, input_sample}), .s_axis_data_tvalid(input_valid),
        .s_axis_data_tready(input_ready), .s_axis_data_tlast(input_last),
        .m_axis_data_tdata(output_data), .m_axis_data_tvalid(output_valid),
        .m_axis_data_tready(output_ready), .m_axis_data_tlast(output_last),
        .event_tlast_unexpected(unexpected_last), .event_tlast_missing(missing_last));
    always @(posedge clk) if (output_valid && output_ready) begin
        bin_index <= output_last ? 0 : bin_index + 1'b1;
        if (completed_frames == 0 && bin_index == 0) impulse_bin0 <= fft_real;
        if (completed_frames == 0 && bin_index == 511) impulse_bin511 <= fft_real;
        if (completed_frames == 1 && bin_index == 32) tone_bin32 <= fft_real;
        if (completed_frames == 1 && bin_index == 480) tone_bin480 <= fft_real;
        if (output_last) completed_frames <= completed_frames + 1;
    end
    initial begin
        #100 reset_n = 1; config_valid = 1;
        @(posedge clk); while (!config_ready) @(posedge clk);
        @(negedge clk); config_valid = 0;
        for (frame = 0; frame < 2; frame = frame + 1) begin
            phase = frame + 1;
            for (n = 0; n < 512; n = n + 1) begin
                if (frame == 0) input_sample = (n == 0) ? 1024 : 0;
                else input_sample = $rtoi(1000.0*$cos(6.283185307179586*32*n/512.0));
                input_valid = 1; input_last = (n == 511);
                @(posedge clk); while (!input_ready) @(posedge clk);
                @(negedge clk);
            end
            input_valid = 0; input_last = 0;
            wait (completed_frames == frame + 1);
            @(negedge clk);
        end
        #100 done = 1;
        // Impulse -> all bins 1024+j0. Cosine -> ~256000 at bins32 and480.
        $display("DONE fft_forward_tb: impulse=%0d,%0d tone=%0d,%0d",
                 impulse_bin0, impulse_bin511, tone_bin32, tone_bin480);
        $finish;
    end
    initial begin
        #1000000; $fatal(1, "fft_forward_tb timed out");
    end
endmodule
