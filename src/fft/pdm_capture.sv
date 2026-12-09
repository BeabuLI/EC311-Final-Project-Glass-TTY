`timescale 1ns/1ps

module pdm_capture #(
    parameter integer WARMUP_SAMPLES = 320,
    parameter integer MIC_HALF_PERIOD = 25,
    parameter integer CAPTURE_LEAD = 5
) (
    input  wire               clk,
    input  wire               rst,
    input  wire               mic_data,

    output reg                mic_clk,
    output reg                sample_tick,
    output reg signed [15:0]  pcm_sample,
    output reg                pcm_valid
);
    localparam integer WARMUP_BITS = (WARMUP_SAMPLES < 2) ? 1 : $clog2(WARMUP_SAMPLES + 1);
    localparam [WARMUP_BITS-1:0] WARMUP_END = WARMUP_BITS'(WARMUP_SAMPLES);
    localparam integer HALF_PERIOD_BITS = (MIC_HALF_PERIOD < 2) ? 1 : $clog2(MIC_HALF_PERIOD);
    localparam [HALF_PERIOD_BITS-1:0] HALF_PERIOD_END = HALF_PERIOD_BITS'(MIC_HALF_PERIOD - 1);
    localparam [HALF_PERIOD_BITS-1:0] CAPTURE_COUNT = HALF_PERIOD_BITS'(MIC_HALF_PERIOD - 1 - CAPTURE_LEAD);

    reg [HALF_PERIOD_BITS-1:0] half_period;
    reg [6:0] decimation_count;
    reg [WARMUP_BITS-1:0] warmup_count;
    reg pdm_bit, pdm_valid;
    reg signed [23:0] integrator1, integrator2, integrator3;
    reg signed [23:0] delay1, delay2, delay3;
    reg signed [23:0] decimated, difference1, difference2;
    reg [2:0] comb_valid;
    wire signed [23:0] difference3 = difference2 - delay3;

    // L/R select is low. Capture late in the low half-cycle, 50 ns before
    // the next rising edge on the microphone clock pin.
    always @(posedge clk) begin
        if (rst) begin
            mic_clk <= 0;
            half_period <= 0;
            pdm_bit <= 0;
            pdm_valid <= 0;
        end else begin
            if (half_period == HALF_PERIOD_END) begin
                half_period <= 0;
                mic_clk <= ~mic_clk;
            end else begin
                half_period <= half_period + 1'b1;
            end

            pdm_valid <= !mic_clk && half_period == CAPTURE_COUNT;
            if (!mic_clk && half_period == CAPTURE_COUNT) pdm_bit <= mic_data;
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            integrator1 <= 0;
            integrator2 <= 0;
            integrator3 <= 0;
            decimation_count <= 0;
            warmup_count <= 0;
            sample_tick <= 0;
            decimated <= 0;
            comb_valid <= 0;
            delay1 <= 0;
            delay2 <= 0;
            delay3 <= 0;
            difference1 <= 0;
            difference2 <= 0;
            pcm_sample <= 0;
            pcm_valid <= 0;
        end else begin
            sample_tick <= 0;
            if (pdm_valid) begin
                // CIC integrators and combs use the same wrapping width.
                integrator1 <= integrator1 + (pdm_bit ? 24'sd1 : -24'sd1);
                integrator2 <= integrator2 + integrator1;
                integrator3 <= integrator3 + integrator2;
                if (decimation_count == 124) begin
                    decimation_count <= 0;
                    sample_tick <= 1;
                    decimated <= integrator3;
                    if (warmup_count != WARMUP_END) warmup_count <= warmup_count + 1'b1;
                end else begin
                    decimation_count <= decimation_count + 1'b1;
                end
            end

            comb_valid <= {comb_valid[1:0], sample_tick};
            if (comb_valid[0]) begin
                delay1 <= decimated;
                difference1 <= decimated - delay1;
            end

            if (comb_valid[1]) begin
                delay2 <= difference1;
                difference2 <= difference1 - delay2;
            end

            pcm_valid <= comb_valid[2] && warmup_count == WARMUP_END;
            
            if (comb_valid[2]) begin
                delay3 <= difference2;
                // The CIC full-scale gain is 125^3. Dividing by 64 gives
                // a peak below 32768 while preserving the signed PCM range.
                pcm_sample <= difference3[21:6];
            end
        end
    end
endmodule
