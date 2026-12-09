`timescale 1ns/1ps
module fft_audio_top_tb;
    // Simulation clock=4 MHz; divider=1 keeps the real 2 MHz PDM/16 kHz PCM.
    // This reduces idle system cycles while preserving microphone sample times.
    reg clk = 0, reset_n = 0, mic_data = 0, sw_highpass = 0, sw_lowpass250 = 0;
    wire mic_clk, mic_lrsel, band_valid, frame_last, data_reset, data_error;
    wire [1:0] frame_filter;
    wire [7:0] band_index;
    wire [8:0] band_count;
    wire [63:0] original_power, filtered_power;
    wire [31:0] frame_id;
    reg band_ready = 1, done = 0;
    reg [2:0] phase = 0;
    wire signed [15:0] captured_pcm = dut.mic_pcm;
    wire captured_valid = dut.mic_valid;
    wire [9:0] fifo_count = dut.capture_fifo.count;
    integer pdm_index = 0, density_accumulator = 0, density;
    integer completed_frames = 0;
    reg [63:0] lp_1khz = 0, hp_1khz = 0, raw_1khz = 0;
    always #125 clk = ~clk;
    fft_audio_top #(.MIC_WARMUP_SAMPLES(4), .MIC_HALF_PERIOD(1),
                    .MIC_CAPTURE_LEAD(0)) dut (.*);

    // First-order PDM model: density follows a 1 kHz sine at the 2 MHz bit rate.
    always @(negedge mic_clk) if (reset_n) begin
        density = 128 + $rtoi(64.0*$sin(6.283185307179586*pdm_index/2000.0));
        density_accumulator = density_accumulator + density;
        pdm_index = pdm_index + 1;
        if (density_accumulator >= 256) begin
            density_accumulator = density_accumulator - 256;
            #70 mic_data = 1;
        end else begin
            #70 mic_data = 0;
        end
    end
    always @(posedge clk) if (band_valid && band_ready) begin
        if (band_index == 4) begin
            raw_1khz <= original_power;
            if (frame_filter) hp_1khz <= filtered_power;
            else lp_1khz <= filtered_power;
        end
        if (frame_last) completed_frames <= completed_frames + 1;
    end
    initial begin
        #2000 reset_n = 1; phase = 1;
        #16000000 sw_highpass = 1; phase = 2;
        // Change halfway through frame0. That frame stays LP; frame1 becomes HP.
        wait (completed_frames == 2);
        #2000 phase = 3; reset_n = 0;
        #2000 reset_n = 1;
        #2000 done = 1;
        // First frame band4 is strong in both paths; second is suppressed by HP.
        $display("DONE fft_audio_top_tb: raw=%0d LP=%0d HP=%0d", raw_1khz, lp_1khz, hp_1khz);
        $finish;
    end
    initial begin
        #80000000; $fatal(1, "fft_audio_top_tb timed out");
    end
endmodule
