`timescale 1ns/1ps
module fft_spectrum_tb;
    reg clk = 0, rst = 1;
    reg [1:0] filter_select = 0;
    reg signed [15:0] pcm_in = 0;
    reg pcm_in_valid = 0, band_ready = 1;
    wire pcm_in_ready, band_valid, frame_last, frame_error;
    wire [1:0] frame_filter;
    wire [7:0] band_index;
    wire [8:0] band_count;
    wire [63:0] original_power, filtered_power;
    wire [31:0] frame_id;
    reg [2:0] phase = 0;
    reg done = 0;
    integer n, frame, completed_frames = 0;
    reg [63:0] lp_1khz = 0, lp_3khz = 0, hp_1khz = 0, hp_3khz = 0;
    reg [63:0] raw_1khz = 0, raw_3khz = 0;
    always #5 clk = ~clk;
    fft_spectrum dut (.*);
    // Snapshot the important bands so their powers remain visible in the wave.
    always @(posedge clk) if (band_valid && band_ready) begin
        if (band_index == 4) begin
            raw_1khz <= original_power;
            if (frame_filter) hp_1khz <= filtered_power;
            else lp_1khz <= filtered_power;
        end
        if (band_index == 12) begin
            raw_3khz <= original_power;
            if (frame_filter) hp_3khz <= filtered_power;
            else lp_3khz <= filtered_power;
        end
        if (frame_last) completed_frames <= completed_frames + 1;
    end
    initial begin
        #100 rst = 0;
        // Two identical 512-sample frames: 1 kHz + 3 kHz, each 4000 counts.
        // Loop only generates the required samples; handshakes control timing.
        for (frame = 0; frame < 2; frame = frame + 1) begin
            @(negedge clk); filter_select = frame; phase = frame + 1;
            for (n = 0; n < 512; n = n + 1) begin
                pcm_in = $rtoi(4000.0*$cos(6.283185307179586*32*n/512.0)
                             +4000.0*$cos(6.283185307179586*96*n/512.0));
                pcm_in_valid = 1;
                @(posedge clk);
                while (!pcm_in_ready) @(posedge clk);
                @(negedge clk);
            end
            pcm_in_valid = 0;
            wait (completed_frames == frame + 1);
        end
        #100 phase = 3; done = 1;
        // 32 bands/frame, IDs 0 then 1. LP preserves band4; HP preserves band12.
        $display("DONE fft_spectrum_tb: LP=%0d,%0d HP=%0d,%0d",
                 lp_1khz, lp_3khz, hp_1khz, hp_3khz);
        $finish;
    end
    initial begin
        wait (band_valid); @(negedge clk); band_ready = 0;
        #200 band_ready = 1; // band_index, power and metadata must stay stable.
    end
    initial begin
        #1000000; $fatal(1, "fft_spectrum_tb timed out");
    end
endmodule
