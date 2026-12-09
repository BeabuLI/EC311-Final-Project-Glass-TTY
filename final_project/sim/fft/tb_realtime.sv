`timescale 1ns/1ps

// Sustained live-input deadline check, separate from the teaching waveforms.
// The system clock is slowed to 4 MHz while PDM stays 2 MHz and PCM stays
// 16 kHz. Processing therefore gets 25 times less clock budget than hardware.
// Use the largest supported band count to include the longest output burst.
module tb_realtime;
    localparam integer NUM_FRAMES = 8;
    localparam integer NUM_BANDS = 256;
    reg clk = 0, reset_n = 0, mic_data = 0, sw_highpass = 0, sw_lowpass250 = 0;
    wire mic_clk, mic_lrsel, band_valid, frame_last, data_reset, data_error;
    wire [1:0] frame_filter;
    wire [7:0] band_index;
    wire [8:0] band_count;
    wire [63:0] original_power, filtered_power;
    wire [31:0] frame_id;
    wire band_ready = 1; // Integration contract: consume each output burst.
    wire [9:0] fifo_count = dut.capture_fifo.count;
    integer captured_samples = 0, accepted_samples = 0, completed_frames = 0;
    integer expected_band = 0, peak_fifo_count = 0;
    integer pdm_index = 0, accumulator = 0, density;
    time frame_input_end [0:NUM_FRAMES-1];
    time previous_pcm = 0, previous_frame = 0;
    time latency_ns = 0, max_latency_ns = 0, frame_interval_ns = 0;
    reg passed = 0;
    always #125 clk = ~clk;
    fft_audio_top #(.NUM_BANDS(NUM_BANDS), .MIC_WARMUP_SAMPLES(4),
                    .MIC_HALF_PERIOD(1), .MIC_CAPTURE_LEAD(0)) dut (.*);

    always @(negedge mic_clk) if (reset_n) begin
        density = 128 + $rtoi(64.0*$sin(6.283185307179586*pdm_index/2000.0));
        accumulator = accumulator + density;
        pdm_index = (pdm_index + 1) % 2000;
        if (accumulator >= 256) begin
            accumulator = accumulator - 256;
            #70 mic_data = 1;
        end else begin
            #70 mic_data = 0;
        end
    end

    always @(posedge clk) if (reset_n && !data_reset) begin
        if (data_error) $fatal(1, "Live processing faulted");
        if (fifo_count > peak_fifo_count) peak_fifo_count = fifo_count;
        if (fifo_count >= 64) $fatal(1, "FIFO backlog exceeded 4 ms of audio");
        if (dut.mic_valid) begin
            if (previous_pcm != 0 && $time - previous_pcm != 62500)
                $fatal(1, "Capture did not maintain 16 kHz");
            previous_pcm = $time;
            captured_samples = captured_samples + 1;
            if (captured_samples % 512 == 256) sw_highpass <= ~sw_highpass;
        end
        if (!dut.fifo_empty && dut.pcm_ready) begin
            if (accepted_samples % 512 == 511 && accepted_samples/512 < NUM_FRAMES)
                frame_input_end[accepted_samples/512] = $time;
            accepted_samples = accepted_samples + 1;
        end
        if (band_valid && band_ready) begin
            if (band_index != expected_band || band_count != NUM_BANDS || frame_id != completed_frames)
                $fatal(1, "Missing, repeated or misordered spectrum data");
            if (frame_last != (expected_band == NUM_BANDS-1))
                $fatal(1, "Incorrect frame boundary");
            expected_band = expected_band + 1;
            if (frame_last) begin
                latency_ns = $time - frame_input_end[completed_frames];
                if (latency_ns > max_latency_ns) max_latency_ns = latency_ns;
                if (latency_ns > 2000000) $fatal(1, "Post-input processing exceeded 2 ms deadline");
                if (previous_frame != 0) begin
                    frame_interval_ns = $time - previous_frame;
                    if (frame_interval_ns < 31900000 || frame_interval_ns > 32100000)
                        $fatal(1, "Spectrum did not maintain the 32 ms frame cadence");
                end
                previous_frame = $time;
                completed_frames = completed_frames + 1;
                expected_band = 0;
            end
        end
    end
    initial begin
        #2000 reset_n = 1;
        wait (completed_frames == NUM_FRAMES);
        #1;
        if (data_error || accepted_samples != NUM_FRAMES*512 || captured_samples < accepted_samples)
            $fatal(1, "Continuous sample accounting failed");
        passed = 1;
        $display("PASS tb_realtime: %0d frames, %0d bands/frame, %0d accepted PCM samples, peak FIFO=%0d/512, max post-input latency=%0d ns, last frame interval=%0d ns (4 MHz stress clock)",
                 completed_frames, NUM_BANDS, accepted_samples, peak_fifo_count, max_latency_ns, frame_interval_ns);
        $finish;
    end
    initial begin
        #280000000; $fatal(1, "Live processing failed to complete eight frames on schedule");
    end
endmodule
