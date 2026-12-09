`timescale 1ns/1ps
module pdm_capture_tb;
    reg clk = 0, rst = 1, mic_data = 0;
    wire mic_clk, sample_tick, pcm_valid;
    wire signed [15:0] pcm_sample;
    reg [2:0] phase = 0;
    reg balanced_bit = 0, done = 0;
    reg signed [15:0] positive_level = 0, negative_level = 0, balanced_level = 0;
    always #5 clk = ~clk;
    // Only shorten startup; keep the real 100 MHz / 2 MHz / 16 kHz timing.
    pdm_capture #(.WARMUP_SAMPLES(4)) dut (.*);

    // A PDM microphone changes data during the low clock half-cycle.
    always @(negedge mic_clk) begin
        balanced_bit = ~balanced_bit;
        #70;
        case (phase)
            1: mic_data = 1; // 100% ones -> positive DC
            2: mic_data = 0; // 0% ones -> negative DC
            default: mic_data = balanced_bit; // 50% ones -> near zero
        endcase
    end

    initial begin
        #80 rst = 0;
        #500000 phase = 1; // Allow CIC startup to settle at balanced PDM.
        #500000 positive_level = pcm_sample; phase = 2; // Expect +30517.
        #500000 negative_level = pcm_sample; phase = 3; // Expect -30518.
        #500000 balanced_level = pcm_sample; // Expect 0 or -1 from quantization.
        phase = 4; rst = 1;
        #100 rst = 0; // pcm_valid drops and startup runs again.
        #300000 done = 1;
        // mic_clk period=500 ns. sample_tick/pcm_valid period=62.5 us.
        $display("DONE pdm_capture_tb: positive=%0d negative=%0d balanced=%0d",
                 positive_level, negative_level, balanced_level);
        $finish;
    end
endmodule
